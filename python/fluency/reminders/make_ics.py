"""Gera data/reminders/fluency-lab.ics: lembretes provisórios até o app existir (Fase 0).

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.reminders.make_ics
Depois importe o .ics no calendário do celular. Para mudar dias e horários, edite EVENTS
e rode de novo, ou ajuste direto no calendário.
"""

import hashlib
from datetime import datetime, timezone
from fluency.paths import REMINDERS

OUT = REMINDERS / "fluency-lab.ics"
TZID = "America/Sao_Paulo"  # UTC-3, sem horário de verão desde 2019

THEMES = ("1) Tell me about yourself and your work. "
          "2) Describe a normal day in your life, from morning to night. "
          "3) Tell me about a project or problem you worked on recently: what happened, and what did you learn?")
HOW = ("1 min para planejar, sem escrever e sem consultar nada; 2 min de fala sem parar nem recomeçar; "
       "um arquivo por tema, com a data no nome (ex.: 2026-10-25-tema1.m4a).")

EVENTS = [
    {"key": "mes0", "summary": "Fluency Lab: mês 0 (monólogos + EF SET)",
     "start": "20261031T100000", "minutes": 75, "rrule": None,
     "description": f"Gravar os 3 temas fixos. {THEMES} {HOW} "
                    "Depois fazer o EF SET de 2 habilidades: https://efset.org/ef-set-50 e anotar o resultado."},
    {"key": "mensal", "summary": "Fluency Lab: medição mensal (monólogos)",
     "start": "20261205T100000", "minutes": 20, "rrule": "FREQ=MONTHLY;BYDAY=1SA",
     "description": f"Os 3 temas fixos e mais 1 tema novo. {THEMES} {HOW}"},
    {"key": "efset", "summary": "Fluency Lab: EF SET liberado (90 dias)",
     "start": "20270130T100000", "minutes": 60, "rrule": "FREQ=WEEKLY;INTERVAL=13",
     "description": "EF SET de 2 habilidades: https://efset.org/ef-set-50 (limite da EF: 1 teste a cada 90 dias). "
                    "Se o último teste foi em outra data, mova a série para 90 dias depois dele."},
    {"key": "pratica", "summary": "Fluency Lab: prática do dia",
     "start": "20261026T190000", "minutes": 30, "rrule": "FREQ=DAILY",
     "description": "Fase 0 (docs/02): shadowing com transcrição, 4/3/2 gravando, ditado de 1 min."},
    {"key": "gravador", "summary": "Fluency Lab: gravador",
     "start": "20261101T200000", "minutes": 10, "rrule": "FREQ=WEEKLY;BYDAY=SU",
     "description": "Copiar as gravações da semana e carregar a bateria do gravador."},
]


def escape(text):
    return text.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")


def fold(line):
    """Quebra linhas longas em 75 octetos, como pede o RFC 5545."""
    data, parts = line.encode("utf-8"), []
    while len(data) > 75:
        cut = 75 if not parts else 74
        while (data[cut] & 0xC0) == 0x80:  # não corta no meio de um caractere UTF-8
            cut -= 1
        parts.append(data[:cut])
        data = data[cut:]
    parts.append(data)
    return "\r\n ".join(p.decode("utf-8") for p in parts)


def main():
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//fluency-lab//lembretes//PT", "CALSCALE:GREGORIAN",
             "BEGIN:VTIMEZONE", f"TZID:{TZID}", "BEGIN:STANDARD", "DTSTART:19700101T000000",
             "TZOFFSETFROM:-0300", "TZOFFSETTO:-0300", "TZNAME:-03", "END:STANDARD", "END:VTIMEZONE"]
    for e in EVENTS:
        uid = hashlib.sha1(e["key"].encode()).hexdigest()[:16] + "@fluency-lab"
        lines += ["BEGIN:VEVENT", f"UID:{uid}", f"DTSTAMP:{stamp}", f"DTSTART;TZID={TZID}:{e['start']}",
                  f"DURATION:PT{e['minutes']}M", f"SUMMARY:{escape(e['summary'])}", f"DESCRIPTION:{escape(e['description'])}"]
        if e["rrule"]:
            lines.append(f"RRULE:{e['rrule']}")
        lines += ["BEGIN:VALARM", "ACTION:DISPLAY", f"DESCRIPTION:{escape(e['summary'])}", "TRIGGER:PT0M", "END:VALARM",
                  "END:VEVENT"]
    lines.append("END:VCALENDAR")
    OUT.write_text("\r\n".join(fold(l) for l in lines) + "\r\n", encoding="utf-8", newline="")
    print(f"{OUT} ({len(EVENTS)} eventos)")


if __name__ == "__main__":
    main()
