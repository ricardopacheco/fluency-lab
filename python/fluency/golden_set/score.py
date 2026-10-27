"""Pontua as respostas de um modelo (corretor) contra o gabarito.

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.golden_set.score data/golden-set/results/<respostas>.jsonl [--report data/golden-set/results/<relatorio>.md]

Cada linha do arquivo de respostas:
{"id": "GS-001", "has_error": true, "corrected": "...", "errors": [{"span": "...", "type": "...", "correction": "..."}]}
"""

import argparse
from collections import Counter, defaultdict

from fluency.golden_set.common import load_items, load_jsonl, normalize, token_range


def ratio(part, total):
    return part / total if total else 0.0


def f_beta(precision, recall, beta=0.5):
    b2 = beta * beta
    return (1 + b2) * precision * recall / (b2 * precision + recall) if precision + recall else 0.0


def wilson(part, total, z=1.96):
    """Intervalo de confiança de 95% (Wilson) para uma proporção."""
    if not total:
        return (0.0, 0.0)
    p = part / total
    center = (p + z * z / (2 * total)) / (1 + z * z / total)
    margin = z * ((p * (1 - p) / total + z * z / (4 * total * total)) ** 0.5) / (1 + z * z / total)
    return (center - margin, center + margin)


def fmt(part, total):
    low, high = wilson(part, total)
    return f"{part}/{total} ({ratio(part, total):.1%}; IC95% {low:.0%}–{high:.0%})"


def overlaps(a, b):
    return a is not None and b is not None and a[0] < b[1] and b[0] < a[1]


def score(items, predictions):
    by_id = {p.get("id"): p for p in predictions}
    stats = Counter()
    per_type = defaultdict(Counter)
    per_theme = defaultdict(Counter)
    cases = defaultdict(list)

    for item in items:
        pred = by_id.get(item["id"])
        if pred is None:
            stats["missing"] += 1
            cases["missing"].append((item, None))
            continue
        if item.get("disputed"):
            # As fontes discordam: a resposta é registrada, mas não pontuada.
            stats["disputed"] += 1
            cases["disputed"].append((item, pred))
            continue
        stats["scored"] += 1
        gold_error = bool(item.get("errors"))
        pred_error = bool(pred.get("has_error"))
        pred_errors = pred.get("errors") or []
        corrected = pred.get("corrected") or item["text"]
        fixed = normalize(corrected) in {normalize(a) for a in item["accepted"]}
        pred_ranges = [token_range(item["text"], e.get("span")) for e in pred_errors]
        stats["pred_spans"] += len(pred_ranges)
        stats["invalid_spans"] += sum(1 for r in pred_ranges if r is None)

        if gold_error:
            stats["gold_error"] += 1
            if not pred_error:
                stats["fn"] += 1
                cases["missed"].append((item, pred))
            else:
                stats["tp"] += 1
                if fixed:
                    stats["good_fix"] += 1
                else:
                    cases["wrong_fix"].append((item, pred))
            success = pred_error and fixed
            for gold in item["errors"]:
                gold_range = token_range(item["text"], gold["span"])
                matches = [e for e, r in zip(pred_errors, pred_ranges) if overlaps(gold_range, r)]
                per_type[gold["type"]]["total"] += 1
                per_type[gold["type"]]["fixed"] += success
                if matches:
                    per_type[gold["type"]]["found"] += 1
                    if any(m.get("type") == gold["type"] for m in matches):
                        per_type[gold["type"]]["same_type"] += 1
        else:
            stats["gold_ok"] += 1
            # Reescrever uma frase correta também conta como correção indevida.
            if pred_error or not fixed:
                stats["fp"] += 1
                cases["overcorrected"].append((item, pred))
            else:
                stats["tn"] += 1
            success = not pred_error and fixed

        keys = [item["theme"], f"level:{item.get('level', 'core')}"] + [f"tag:{t}" for t in item.get("tags", [])]
        for key in keys:
            per_theme[key]["total"] += 1
            per_theme[key]["ok"] += success

    return stats, per_type, per_theme, cases


def summary(stats):
    precision = ratio(stats["tp"], stats["tp"] + stats["fp"])
    recall = ratio(stats["tp"], stats["tp"] + stats["fn"])
    unsafe = stats["fp"] + (stats["tp"] - stats["good_fix"])
    return [
        ("Itens pontuados", f"{stats['scored']} (faltando: {stats['missing']}, disputados fora: {stats['disputed']})"),
        ("Ensinaria algo errado", fmt(unsafe, stats["scored"])),
        ("Deixaria passar um erro", fmt(stats["fn"], stats["gold_error"])),
        ("Erros corrigidos certo", fmt(stats["good_fix"], stats["gold_error"])),
        ("Correção indevida (frases corretas)", fmt(stats["fp"], stats["gold_ok"])),
        ("Precisão (detecção)", fmt(stats["tp"], stats["tp"] + stats["fp"])),
        ("Cobertura (detecção)", fmt(stats["tp"], stats["tp"] + stats["fn"])),
        ("F0.5 (detecção)", f"{f_beta(precision, recall):.3f}"),
        ("Spans inventados", fmt(stats["invalid_spans"], stats["pred_spans"])),
    ]


def render_report(source, stats, per_type, per_theme, cases):
    lines = [f"# Pontuação: `{source}`", "", "| Métrica | Valor |", "|---|---|"]
    lines += [f"| {name} | {value} |" for name, value in summary(stats)]
    lines += ["",
              "- **Ensinaria algo errado** = correções indevidas + erros corrigidos para uma frase que não está no gabarito.",
              "- **Deixaria passar um erro** = frases erradas tratadas como corretas, o que confirma o erro para quem está aprendendo.",
              "- Com ~140 erros, uma diferença de poucos pontos entre duas versões costuma ser ruído: olhe os intervalos.", "",
              "## Por tipo de erro", "",
              "| Tipo | Erros | Corrigido certo (item) | Trecho achado | Tipo certo |", "|---|---|---|---|---|"]
    for name, c in sorted(per_type.items(), key=lambda kv: ratio(kv[1]["fixed"], kv[1]["total"])):
        lines.append(f"| {name} | {c['total']} | {ratio(c['fixed'], c['total']):.0%} "
                     f"| {ratio(c['found'], c['total']):.0%} | {ratio(c['same_type'], c['total']):.0%} |")
    lines += ["", "\"Trecho achado\" depende de o modelo citar o trecho certo; \"Corrigido certo\" mede o item inteiro."]
    lines += ["", "## Por tema e nível (itens resolvidos certo)", "", "| Tema | Itens | Certos |", "|---|---|---|"]
    for name, c in sorted(per_theme.items(), key=lambda kv: ratio(kv[1]["ok"], kv[1]["total"])):
        lines.append(f"| {name} | {c['total']} | {ratio(c['ok'], c['total']):.0%} |")

    titles = {
        "overcorrected": "Correções indevidas (frase correta tratada como errada)",
        "wrong_fix": "Erro detectado, mas corrigido para algo fora do gabarito",
        "missed": "Erros não detectados",
        "missing": "Sem resposta",
        "disputed": "Itens disputados (fora da pontuação; as fontes discordam)",
    }
    for key, title in titles.items():
        if not cases[key]:
            continue
        lines += ["", f"## {title} ({len(cases[key])})", "", "| ID | Frase | Resposta do modelo | Gabarito |", "|---|---|---|---|"]
        for item, pred in cases[key]:
            answer = "—" if pred is None else pred.get("corrected", "")
            if pred and pred.get("errors"):
                answer += " (" + "; ".join(f"{e.get('type')}: {e.get('span')} → {e.get('correction')}" for e in pred["errors"]) + ")"
            gold = item["accepted"][0] if item.get("errors") else "✅ correta"
            lines.append(f"| {item['id']} | {item['text']} | {answer.replace('|', '/')} | {gold} |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("predictions")
    parser.add_argument("--report", help="caminho do relatório em Markdown")
    args = parser.parse_args()

    items = load_items()
    stats, per_type, per_theme, cases = score(items, load_jsonl(args.predictions))
    for name, value in summary(stats):
        print(f"{name:<38} {value}")
    if args.report:
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(render_report(args.predictions, stats, per_type, per_theme, cases))
        print(f"\nrelatório: {args.report}")


if __name__ == "__main__":
    main()
