"""Lista de episódios por fonte, com caixas de marcar, para baixar em partes.

Uso:
  PYTHONPATH=python python3 -m fluency.pipeline.catalog refresh            # lê as fontes e atualiza as listas (mantém as marcações)
  PYTHONPATH=python python3 -m fluency.pipeline.catalog status             # quantos marcados, tamanho, quantos já baixados
  PYTHONPATH=python python3 -m fluency.pipeline.catalog select --only bbc_6min --all          # marca todos
  PYTHONPATH=python python3 -m fluency.pipeline.catalog select --only gotime --latest 10      # marca os 10 mais recentes com transcrição
  PYTHONPATH=python python3 -m fluency.pipeline.catalog fetch [--dry-run]  # baixa o que está marcado e ainda não está no disco

Cada fonte tem data/pipeline/catalog/<id>.md: marque "- [x]" no que quer baixar.
Os dados ficam em data/pipeline/catalog/<id>.jsonl; o .md é a vista editável e manda
nas marcações. O que foi baixado vai para tmp/downloads/feeds/<id>/<item>/ e entra no manifesto.
"""

import argparse
import difflib
import hashlib
import html
import json
import re
import time
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime
from email.utils import parsedate_to_datetime
from functools import lru_cache

from fluency.paths import DOWNLOADS, PIPELINE
from fluency.pipeline.fetch import USER_AGENT, download, load_lock, log, sha256, update_lock

FEEDS = PIPELINE / "feeds.json"
CATALOG = PIPELINE / "catalog"
FEED_DATA = DOWNLOADS / "feeds"
CHANGELOG_REPO = DOWNLOADS / "tier1" / "changelog_transcripts"
DELAY = 1.0  # segundos entre requisições, para não sobrecarregar os sites
LINE = re.compile(r"^- \[( |x|X)\] `([^`]+)`")
ITUNES_EPISODE = "{http://www.itunes.com/dtds/podcast-1.0.dtd}episode"
ITUNES_TYPE = "{http://www.itunes.com/dtds/podcast-1.0.dtd}episodeType"
CONTENT = "{http://purl.org/rss/1.0/modules/content/}encoded"
PODCAST_TRANSCRIPT = "{https://podcastindex.org/namespace/1.0}transcript"
VOA_ENTRY = re.compile(r'(?s)<span class="date[^"]*"\s*>([^<]+)</span>\s*<a href="(/a/[^"]+/(\d+)\.html)"\s*>\s*<h4[^>]*title="([^"]*)"')
VOA_MP3 = re.compile(r'https://voa-audio\.voanews\.eu/[^"&\s]+?(?:_hq)?\.mp3')


def fetch_text(url):
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read().decode("utf-8", "replace"), response.geturl()


def changelog_show(feed, item):
    """Programa e número do episódio. O feed do The Changelog mistura programas (podcast, news, friends)
    e os números se repetem entre eles."""
    link = item.findtext("link") or ""
    m = re.search(r"changelog\.com/([a-z]+)/(\d+)/?$", link)
    if m:
        return m.group(1), m.group(2)
    # O Practical AI saiu do Changelog e os links perderam o número; o feed ainda informa o episódio.
    return feed["show_dir"], (item.findtext(ITUNES_EPISODE) or "").strip()


def url_exists(url):
    request = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
    time.sleep(DELAY)
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.status == 200
    except urllib.error.HTTPError:
        return False


@lru_cache(maxsize=None)
def robots_rules(host):
    """Os Disallow do grupo "User-agent: *" do robots.txt do site, como regex."""
    try:
        text, _ = fetch_text(f"https://{host}/robots.txt")
    except Exception:
        return []
    rules, applies = [], False
    for line in text.splitlines():
        key, _, value = line.split("#")[0].partition(":")
        key, value = key.strip().lower(), value.strip()
        if key == "user-agent":
            applies = value == "*"
        elif key == "disallow" and applies and value:
            rules.append(re.compile(re.escape(value).replace(r"\*", ".*").replace(r"\$", "$")))
    return rules


def robots_blocked(url):
    parts = urllib.parse.urlsplit(url)
    return any(rule.match(parts.path) for rule in robots_rules(parts.netloc))


def site_page(feed, item):
    """Página do episódio no site da fonte: o link que vem na descrição ou, sem ele, o título
    sem "with Convidado" como slug, conferido no site (Signals and Threads)."""
    text = (item.findtext("description") or "") + (item.findtext(CONTENT) or "")
    m = re.search(re.escape(feed["site"]) + r"[a-z0-9-]+/?", text)
    if m:
        return m.group(0)
    title = re.sub(r"\s+with\s+.*$", "", item.findtext("title") or "")
    url = feed["site"] + re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-") + "/"
    return url if url_exists(url) else None


@lru_cache(maxsize=None)
def quanta_posts(api):
    """Posts da tag do podcast no WordPress da Quanta: título, data e endereço (com a transcrição)."""
    posts, page = [], 1
    while True:
        text, _ = fetch_text(f"{api}&page={page}")
        batch = json.loads(text)
        posts += batch
        if len(batch) < 100:
            return posts
        page += 1
        time.sleep(DELAY)


def quanta_page(feed, item, date):
    """O feed só aponta para a página da Quanta nos episódios antigos; nos outros, o post da tag
    com o mesmo título (ou quase igual, até 3 dias de distância: "Keep Our Secrets" / "Keep Secrets")."""
    link = item.findtext("link") or ""
    if re.match(r"https://www\.quantamagazine\.org/[a-z0-9-]+-\d{8}/$", link):
        return link
    norm = lambda t: re.sub(r"[^a-z0-9]+", " ", html.unescape(t).lower().replace("’", "'")).strip()
    title = norm(item.findtext("title") or "")
    best, score = None, 0.0
    for post in quanta_posts(feed["posts_api"]):
        days = abs((datetime.fromisoformat(post["date"]).date() - date.date()).days)
        ratio = difflib.SequenceMatcher(None, title, norm(post["title"]["rendered"])).ratio()
        if ratio == 1.0 or (days <= 3 and ratio >= 0.8 and ratio > score):
            best, score = post["link"], ratio
            if ratio == 1.0:
                break
    return best


def item_id(feed, item, date):
    link = item.findtext("link") or ""
    if feed["transcript"] == "changelog_repo":
        show, episode = changelog_show(feed, item)
        if episode.isdigit():
            return episode if show == feed["show_dir"] else f"{show}-{episode}"
    if feed["id"] == "bbc_6min":
        return "ep-" + date.strftime("%y%m%d")
    guid = item.findtext("guid") or link or item.findtext("title")
    return date.strftime("%Y%m%d") + "-" + hashlib.sha1(guid.encode()).hexdigest()[:8]


def transcript_for(feed, item, date, number):
    kind = feed["transcript"]
    if kind == "bbc_6min_page":
        return f"https://www.bbc.co.uk/learningenglish/english/features/6-minute-english_{date:%Y}/ep-{date:%y%m%d}"
    if kind == "ted_page":
        # O feed também traz episódios de outros podcasts da TED (Audio Collective), sem página de transcrição.
        link = item.findtext("link") or ""
        return link if re.match(r"https?://(go\.ted\.com|(www\.)?ted\.com/talks)/", link) else None
    if kind == "item_link":
        return item.findtext("link")
    if kind == "changelog_repo":
        show, episode = changelog_show(feed, item)
        if not episode.isdigit():
            return None
        matches = sorted((CHANGELOG_REPO / show).glob(f"*-{episode}.md"))
        return f"repo:{matches[0].relative_to(CHANGELOG_REPO)}" if len(matches) == 1 else None
    if kind == "podcast_tag":
        tag = item.find(PODCAST_TRANSCRIPT)
        return tag.get("url") if tag is not None else None
    if kind == "npr_transcript":
        # O id é o penúltimo trecho do link: npr.org/2026/10/23/nx-s1-5985807/slug.
        m = re.match(r"https://www\.npr\.org/(?:\d{4}/\d{2}/\d{2}/)?([a-z0-9-]+)/[^/]+/?$", item.findtext("link") or "")
        url = f"https://www.npr.org/transcripts/{m.group(1)}" if m else None
        return None if url is None or robots_blocked(url) else url
    if item.findtext(ITUNES_TYPE) == "trailer":
        return None  # trailer não tem página de transcrição
    if kind == "site_page":
        return site_page(feed, item)
    if kind == "quanta_tag":
        return quanta_page(feed, item, date)
    return None


def read_rss(feed):
    text, _ = fetch_text(feed["rss"])
    rows = []
    for item in ET.fromstring(text.encode("utf-8")).iter("item"):
        enclosure = item.find("enclosure")
        if enclosure is None:
            continue
        date = parsedate_to_datetime(item.findtext("pubDate"))
        iid = item_id(feed, item, date)
        audio = enclosure.get("url")
        if feed.get("audio_host"):
            # Arquivo direto, sem os redirecionamentos de rastreio, que inserem propaganda fora da transcrição.
            m = re.search(re.escape(feed["audio_host"]) + r"/[^?]+", audio)
            audio = "https://" + m.group(0) if m else audio
        rows.append({"id": iid, "date": date.strftime("%Y-%m-%d"), "title": " ".join((item.findtext("title") or "").split()),
                     "page": item.findtext("link"), "audio": audio,
                     "audio_bytes": int(enclosure.get("length") or 0),
                     "transcript": transcript_for(feed, item, date, iid), "selected": False})
    return rows


def read_voa_zone(feed):
    """A seção de artigos da VOA: cada artigo tem o texto e o mp3 (o feed do podcast só tem o áudio)."""
    rows, seen = [], set()
    for page in range(feed.get("max_pages", 1000)):
        try:
            text, _ = fetch_text(f"{feed['zone']}?p={page}")
        except urllib.error.HTTPError as e:
            if e.code == 404 and page > 0:
                break  # depois da última página o site responde 404
            raise
        entries = [e for e in VOA_ENTRY.findall(text) if e[2] not in seen]
        if not entries:
            break
        for date, path, number, title in entries:
            seen.add(number)
            url = "https://learningenglish.voanews.com" + path
            rows.append({"id": number, "date": datetime.strptime(date.strip(), "%B %d, %Y").strftime("%Y-%m-%d"),
                         "title": " ".join(html.unescape(title).split()), "page": url, "audio": None,
                         "audio_bytes": 0, "transcript": url, "selected": False})
        time.sleep(DELAY)
    return rows


def read_source(feed):
    return read_voa_zone(feed) if feed.get("type") == "voa_zone" else read_rss(feed)


def load_rows(feed_id):
    path = CATALOG / f"{feed_id}.jsonl"
    return [json.loads(l) for l in path.read_text(encoding="utf-8").splitlines() if l.strip()] if path.exists() else []


def marks_from_md(feed_id):
    path = CATALOG / f"{feed_id}.md"
    marks = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            m = LINE.match(line)
            if m:
                marks[m.group(2)] = m.group(1).lower() == "x"
    return marks


def rows_with_marks(feed_id):
    rows = load_rows(feed_id)
    marks = marks_from_md(feed_id)
    for r in rows:
        r["selected"] = marks.get(r["id"], r["selected"])
    return rows


def downloaded_ids(feed_id, lock):
    prefix = f"feeds/{feed_id}/"
    return {key[len(prefix):].split("/")[0] for key in lock if key.startswith(prefix)}


def size(r):
    return f"{r['audio_bytes'] / 1e6:.0f} MB" if r["audio_bytes"] else "tamanho no download"


def save(feed, rows, lock):
    CATALOG.mkdir(parents=True, exist_ok=True)
    with open(CATALOG / f"{feed['id']}.jsonl", "w", encoding="utf-8") as f:
        for row in rows:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
    done = downloaded_ids(feed["id"], lock)
    selected = [r for r in rows if r["selected"]]
    lines = [f"# {feed['name']}", "",
             f"Licença: {feed['license']}. Marque `[x]` no que quer baixar e rode `PYTHONPATH=python python3 -m fluency.pipeline.catalog fetch`.", "",
             f"Total: {len(rows)} · marcados: {len(selected)} ({sum(r['audio_bytes'] for r in selected) / 1e9:.1f} GB) · já baixados: {len(done)}", ""]
    for r in rows:
        box = "x" if r["selected"] else " "
        status = " ✅" if r["id"] in done else ""
        transcript = "com transcrição" if r["transcript"] else "sem transcrição"
        note = f" · {r['note']}" if r.get("note") else ""
        lines.append(f"- [{box}] `{r['id']}` {r['date']} · {r['title']} · {size(r)} · {transcript}{note}{status}")
    (CATALOG / f"{feed['id']}.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def cmd_refresh(feeds, lock):
    for feed in feeds:
        old = {r["id"]: r for r in rows_with_marks(feed["id"])}
        try:
            rows = read_source(feed)
        except Exception as e:
            log(f"{feed['id']}: falhou ao ler a fonte ({e}); a lista atual fica como está")
            continue
        for r in rows:
            prev = old.get(r["id"], {})
            r["selected"] = prev.get("selected", False) and bool(r["transcript"])  # sem transcrição não entra
            for key in ("audio", "audio_bytes", "note"):  # o que só se descobre no download
                if prev.get(key) and not r.get(key):
                    r[key] = prev[key]
        save(feed, rows, lock)
        log(f"{feed['id']}: {len(rows)} itens, {sum(r['selected'] for r in rows)} marcados")
        time.sleep(DELAY)


def cmd_status(feeds, lock):
    for feed in feeds:
        rows = rows_with_marks(feed["id"])
        selected = [r for r in rows if r["selected"]]
        done = downloaded_ids(feed["id"], lock)
        total = sum(r["audio_bytes"] for r in rows) / 1e9
        print(f"{feed['id']:<14} {len(rows):>5} itens ({total:5.1f} GB) · marcados {len(selected):>4} "
              f"({sum(r['audio_bytes'] for r in selected) / 1e9:5.2f} GB) · baixados {len(done):>4} · "
              f"com transcrição {sum(1 for r in rows if r['transcript'])}")


def cmd_select(feeds, lock, latest, everything, since):
    for feed in feeds:
        rows = rows_with_marks(feed["id"])
        candidates = sorted((r for r in rows if r["transcript"] and r["date"] >= since), key=lambda r: r["date"], reverse=True)
        for r in candidates if everything else candidates[:latest]:
            r["selected"] = True
        save(feed, rows, lock)
        log(f"{feed['id']}: {sum(r['selected'] for r in rows)} marcados")


def bbc_transcript(r):
    # A BBC muda o endereço conforme o ano: com o ano no fim da seção ou sem ele.
    yearly = r["transcript"]
    plain = re.sub(r"6-minute-english_\d{4}/", "6-minute-english/", yearly)
    for url in (yearly, plain):
        try:
            text, _ = fetch_text(url)
        except Exception:
            continue
        if re.search(r"(?i)\btranscript\b", text):  # o título varia: "Transcript" ou "TRANSCRIPT"
            return text, url
    raise RuntimeError("página da transcrição não encontrada")


def transcript_file(feed):
    # A tag podcast:transcript da Elixir Wizards aponta para texto puro; as outras fontes, para páginas.
    return "transcript.txt" if feed["transcript"] == "podcast_tag" else "transcript.html"


def fetch_one(feed, r, folder):
    """Baixa o áudio e a página da transcrição; devolve o endereço da transcrição usado."""
    kind = feed["transcript"]
    if kind == "changelog_repo":
        download(r["audio"], folder / "audio.mp3")
        return r["transcript"]
    if kind == "bbc_6min_page":
        page, url = bbc_transcript(r)
    elif kind == "ted_page":
        _, talk = fetch_text(r["transcript"])  # o link do feed redireciona para a página da palestra
        url = talk.split("?")[0].rstrip("/") + "/transcript"
        page, _ = fetch_text(url)
    else:
        url = r["transcript"]
        page, _ = fetch_text(url)
    if feed.get("type") == "voa_zone":
        mp3s = VOA_MP3.findall(page)
        if not mp3s:
            raise RuntimeError("artigo sem áudio")
        r["audio"] = next((m for m in mp3s if m.endswith("_hq.mp3")), mp3s[0])
    folder.mkdir(parents=True, exist_ok=True)
    (folder / transcript_file(feed)).write_text(page, encoding="utf-8")
    download(r["audio"], folder / "audio.mp3")
    return url


def record(key, entry):
    """Relê o manifesto antes de gravar: outro fetch pode estar rodando ao mesmo tempo."""
    lock = load_lock()
    update_lock(lock, key, entry)
    return lock


def cmd_fetch(feeds, lock, dry_run):
    failures = []
    for feed in feeds:
        rows = rows_with_marks(feed["id"])
        done = downloaded_ids(feed["id"], lock)
        # No manifesto mas sem o áudio no disco (máquina nova): baixa de novo.
        todo = [r for r in rows if r["selected"] and not (r["id"] in done and (FEED_DATA / feed["id"] / r["id"] / "audio.mp3").exists())]
        log(f"{feed['id']}: {len(todo)} para baixar")
        for n, r in enumerate(todo, 1):
            if dry_run:
                print(f"  {r['id']} {r['title'][:60]}")
                continue
            folder = FEED_DATA / feed["id"] / r["id"]
            try:
                if (folder / "audio.mp3").exists() and (r["transcript"].startswith("repo:") or (folder / transcript_file(feed)).exists()):
                    transcript = r["transcript"]  # já está no disco, só faltava no manifesto
                else:
                    transcript = fetch_one(feed, r, folder)
            except Exception as e:
                r["note"] = f"falhou: {e}"
                failures.append((feed["id"], r["id"], str(e)))
                log(f"  {r['id']}: falhou ({e})")
                continue
            r.pop("note", None)
            audio = folder / "audio.mp3"
            r["audio_bytes"] = audio.stat().st_size
            lock = record(str(audio.relative_to(DOWNLOADS)), {"source": feed["id"], "url": r["audio"], "license": feed["license"],
                                                         "size": r["audio_bytes"], "sha256": sha256(audio),
                                                         "transcript": transcript})
            if n % 25 == 0:
                save(feed, rows, lock)
                log(f"  {n}/{len(todo)}")
            time.sleep(DELAY)
        save(feed, rows, lock)
    for f in failures:
        log(f"FALHA {f[0]} {f[1]}: {f[2]}")
    log(f"fim: {len(failures)} falhas")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=["refresh", "status", "select", "fetch"])
    parser.add_argument("--only", nargs="*", default=[])
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--latest", type=int, default=0, help="select: os N mais recentes com transcrição")
    parser.add_argument("--all", action="store_true", help="select: todos com transcrição")
    parser.add_argument("--since", default="0000-00-00", help="select: só a partir desta data (AAAA-MM-DD)")
    args = parser.parse_args()
    feeds = [f for f in json.loads(FEEDS.read_text(encoding="utf-8"))["feeds"] if not args.only or f["id"] in args.only]
    lock = load_lock()
    {"refresh": lambda: cmd_refresh(feeds, lock), "status": lambda: cmd_status(feeds, lock),
     "select": lambda: cmd_select(feeds, lock, args.latest, args.all, args.since),
     "fetch": lambda: cmd_fetch(feeds, lock, args.dry_run)}[args.command]()


if __name__ == "__main__":
    main()
