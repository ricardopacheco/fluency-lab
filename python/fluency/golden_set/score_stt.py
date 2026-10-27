"""Mede se a transcrição mantém os erros falados ou os "corrige" sem avisar.

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.golden_set.score_stt data/golden-set/results/<transcricoes>.jsonl [--report data/golden-set/results/<relatorio>.md]

Cada linha: {"id": "GS-001", "model": "parakeet-ctc", "transcript": "..."}
O áudio é a leitura literal de cada frase (ver RECORDING.md).

Nas frases com erro, a análise olha só o trecho do erro: um engano em outra
parte da frase não conta como "erro corrigido". Números escritos de formas
diferentes ("2020" / "twenty twenty") ainda inflam o WER.
"""

import argparse
from collections import defaultdict

from fluency.golden_set.common import edit_distance, load_items, load_jsonl, normalize, token_range, tokens


def classify_error_region(item, transcript):
    """'corrected' se a transcrição traz a forma certa no lugar do erro,
    'kept' se traz o erro como foi dito, 'other' se trouxe outra coisa."""
    if any(token_range(transcript, c) for e in item["errors"] for c in e["corrections"]):
        return "corrected"
    if all(token_range(transcript, e["span"]) for e in item["errors"]):
        return "kept"
    return "other"


def ratio(part, total):
    return part / total if total else 0.0


def score_model(rows, by_id):
    result = defaultdict(int)
    corrected_ids = []
    word_errors = 0
    reference_words = 0
    for row in rows:
        item = by_id.get(row.get("id"))
        if item is None:
            continue
        transcript = row.get("transcript", "")
        heard = normalize(transcript)
        verbatim = heard == normalize(item["text"])
        word_errors += edit_distance(tokens(item["text"]), heard.split())
        reference_words += len(tokens(item["text"]))
        if item.get("errors"):
            result["error_items"] += 1
            region = classify_error_region(item, transcript)
            result["error_kept"] += region == "kept"
            if region == "corrected":
                result["auto_corrected"] += 1
                corrected_ids.append(item["id"])
        else:
            result["ok_items"] += 1
            result["ok_verbatim"] += verbatim
    result["wer"] = ratio(word_errors, reference_words)
    return result, corrected_ids


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("transcripts")
    parser.add_argument("--report", help="caminho do relatório em Markdown")
    args = parser.parse_args()

    by_id = {i["id"]: i for i in load_items()}
    per_model = defaultdict(list)
    for row in load_jsonl(args.transcripts):
        per_model[row.get("model", "?")].append(row)

    lines = [f"# Transcrição: `{args.transcripts}`", "",
             "| Modelo | Erro mantido (no trecho) | Erro \"corrigido\" (no trecho) | Frases corretas literais | WER |",
             "|---|---|---|---|---|"]
    details = []
    for model, rows in sorted(per_model.items()):
        r, corrected_ids = score_model(rows, by_id)
        lines.append(f"| {model} | {ratio(r['error_kept'], r['error_items']):.0%} ({r['error_kept']}/{r['error_items']}) "
                     f"| {ratio(r['auto_corrected'], r['error_items']):.0%} ({r['auto_corrected']}/{r['error_items']}) "
                     f"| {ratio(r['ok_verbatim'], r['ok_items']):.0%} ({r['ok_verbatim']}/{r['ok_items']}) "
                     f"| {r['wer']:.1%} |")
        if corrected_ids:
            details.append(f"- **{model}** \"corrigiu\": {', '.join(corrected_ids)}")
    report = "\n".join(lines + ([""] + details if details else [])) + "\n"
    print(report)
    if args.report:
        with open(args.report, "w", encoding="utf-8") as f:
            f.write(report)


if __name__ == "__main__":
    main()
