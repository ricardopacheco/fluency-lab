# 06 — Fontes de conteúdo

O uso é pessoal e local, nunca redistribuído. Mesmo assim, cada item do material guarda a fonte e a licença. A pesquisa é de outubro de 2026.

**Modos:**
- **T:** transformação
- **PQ:** pergunta pessoal
- **CUE:** pista PT→EN
- **SH:** shadowing
- **M:** monólogo
- **RP:** roleplay e entrevista
- **PR:** pronúncia
- **N:** nível e frequência

A coluna **Nota** vai de 1 a 5 e indica o quanto a fonte é útil para o app.

## Comece por estas (top 10)

1. **Tatoeba e ManyThings por-eng** (CUE, T).
   - O ManyThings tem 197 mil pares português–inglês, em TSV, sob licença CC BY 2.0 FR.
   - O Tatoeba tem 850 mil gravações em inglês, com licença definida por falante. Só usamos as liberadas.
2. **CEFR-J 1.6 e NGSL / NGSL-Spoken / BSL:** dão o nível de cada palavra e são a base do 80/20.
3. **SUBTLEX-US:** frequência medida em legendas, próxima da fala real.
4. **OpenSubtitles en–pt_BR (OPUS)**, filtrado para 4 a 12 palavras de vocabulário frequente (CUE, PQ). É ruidoso e precisa de revisão.
5. **VOA Learning English com ctc-forced-aligner:** shadowing em domínio público. Já baixado (248 episódios). O site publica só de vez em quando desde os cortes de 2025.
6. **Transcrições do Changelog com os MP3:** conversas entre desenvolvedores, com marcação de tempo (CC BY-SA 4.0).
7. **CMUdict e kaikki.org:** pares mínimos, sílaba tônica e áudio US/UK.
8. **Common Voice EN (US e England):** a mesma frase em muitas vozes, ideal para HVPT. É CC0, mas exige conta.
9. **SBCSAE:** conversas americanas reais, com marcação de tempo (CC BY-ND 3.0 US).
10. **Pacote de entrevista:** Tech Interview Handbook (MIT), os princípios de liderança da Amazon, a série "You're Hired" (British Council) e os temas do IELTS Part 2 e do iteslj para o 4/3/2.

## Listas de frequência e nível

| Fonte | Conteúdo e formato | Licença | Nota → modos |
|---|---|---|---|
| [NGSL 1.2 / NGSL-Spoken / NAWL](https://www.newgeneralservicelist.com/) | 2.809 palavras (~92% do texto geral). A Spoken tem 721 palavras (~90% da fala espontânea). TXT/CSV. | CC BY-SA 4.0 | 5 → N, T |
| BSL 1.2 / TSL 1.2 (mesmo site) | 1.700 palavras de negócios e 1.250 do TOEIC | CC BY-SA 4.0 | 5 → N, RP |
| [SUBTLEX-US](http://crr.ugent.be/programs-data/subtitle-frequencies) | 74 mil palavras, com frequência e classe gramatical. TXT/XLSX. | Livre, com crédito | 5 → N |
| SUBTLEX-UK (mesmo site) | Legendas da BBC: palavras e pares de palavras | Livre, com citação | 4 → N (UK) |
| [CEFR-J Wordlist 1.6](https://www.cefr-j.org/download.html) | 7.801 palavras de A1 a B2, mais o perfil gramatical CEFR-J. XLSX. | Livre, com citação | 5 → N, T |
| [Octanove C1/C2](https://github.com/openlanguageprofiles/olp-en-cefrj) | Extensão para C1 e C2. CSV. | CC BY-SA 4.0 | 3 → N |
| [COCA samples](https://www.wordfrequency.info/samples.asp) | Top 5.000, com frequência por gênero (incluindo fala e TV) | Livre, com crédito | 4 → N |
| [English Vocabulary/Grammar Profile](https://www.englishprofile.org/) | Palavras e mais de 1.200 estruturas gramaticais por nível CEFR. Só consulta na web. | © Cambridge, grátis | 4 → T (desenho dos drills) |
| [Oxford 3000/5000 + Phrase List](https://www.oxfordlearnersdictionaries.com/about/wordlists/) | Palavras de A1 a C1, mais 650 expressões. PDF. | © OUP | 4 → N, T |
| [PHaVE e PHRASE List](https://www.norbertschmitt.co.uk/vocabulary-resources) | Os 150 phrasal verbs mais frequentes e 505 expressões de várias palavras | Acadêmica | 4 → N, CUE |
| [kaikki.org](https://kaikki.org/) | Extração do Wiktionary: phrasal verbs e expressões, com exemplos. JSONL. | CC BY-SA | 3 → N, T |

**Verbo + preposição:** não achamos uma base gratuita pronta. O caminho é extrair da parte em inglês do Tatoeba e do OpenSubtitles com spaCy, para os verbos da NGSL, e conferir com a Oxford Phrase List e o English Vocabulary Profile.

## Frases e diálogos

| Fonte | Conteúdo | Licença | Áudio | Nota → modos |
|---|---|---|---|---|
| [Tatoeba](https://tatoeba.org/en/downloads) | 2,05 milhões de frases em inglês e 445 mil em português. TSV. | CC BY 2.0 FR. O áudio tem licença por falante: vazio = não reutilizável. | 850 mil EN | 5 → CUE, T, SH |
| [ManyThings por-eng](https://www.manythings.org/anki/) | 197 mil pares PT–EN. TSV. | CC BY 2.0 FR | Não | 5 → CUE |
| OpenSubtitles v2018 en–pt_BR ([OPUS](https://opus.nlpl.eu/)) | 61 milhões de pares, com ruído | Citação (Lison & Tiedemann 2016) | Não | 5 → CUE, PQ, T |
| TED2020 en–pt_BR (OPUS) | 417 mil pares | CC BY-NC-ND 4.0 | Pelo TED | 4 → CUE, SH |
| [DailyDialog](https://huggingface.co/datasets/daily_dialog) | 13 mil diálogos do dia a dia. JSON. | CC BY-NC-SA 4.0 | Não | 4 → RP, PQ |
| [Taskmaster-2](https://huggingface.co/datasets/google-research-datasets/taskmaster2) | 17 mil diálogos de serviço: restaurante, voos, hotel | CC BY 4.0 | Não | 4 → RP |
| [SBCSAE](https://linguistics.ucsb.edu/research/santa-barbara-corpus-spoken-american-english) | 60 conversas reais, com marcação de tempo | CC BY-ND 3.0 US | Sim | 5 → SH, PQ |
| [Buckeye](https://buckeyecorpus.osu.edu) | 40 falantes de Ohio, com tempo marcado por palavra e por som | Não comercial, com cadastro | Sim | 3 → SH, PR |

**Corpora de aprendizes**, úteis para levantar os erros típicos de brasileiros: EFCAMDAT 2 (acesso acadêmico; a fatia de brasileiros não foi confirmada) e Speak & Improve 2025 (não comercial).

## Áudio com transcrição (shadowing)

| Fonte | Conteúdo | Licença | Nota → modos |
|---|---|---|---|
| [VOA Learning English](https://learningenglish.voanews.com/) | Americano lento: MP3 com transcrição, *Let's Learn English* e *Everyday Grammar* | Domínio público (exceto material de agências). ⚠️ Fazer cópia local. | 5 → SH, T |
| [Changelog transcripts](https://github.com/thechangelog/transcripts) | Markdown com tempo marcado (Go Time, JS Party, Practical AI) e MP3 públicos | CC BY-SA 4.0 | 5 → SH, RP, M |
| [Common Voice EN](https://datacollective.mozillafoundation.org/) | 2,5 milhões de clipes, com marca de sotaque (US e England) | CC0, exige conta | 4 → SH, PR |
| BBC 6 Minute English / The English We Speak | Britânico: MP3 com PDF da transcrição | Uso pessoal | 4 → SH, M |
| [British Council "You're Hired"](https://learnenglish.britishcouncil.org/business-english/youre-hired) | Série B1/B2 sobre entrevista de emprego, com transcrição | Uso pessoal | 4 → RP, SH |
| [TED-LIUM 3](https://openslr.org/51) | 452 h de palestras com tempo marcado | CC BY-NC-ND | 4 → SH, M |
| [ELLLO](https://elllo.org) | Mais de 3.000 mini-entrevistas, com vários sotaques | Uso educacional | 3 → SH |
| YouTube + yt-dlp | Legendas com tempo por palavra | Zona cinzenta (uso pessoal) | 4 → SH |

**Alinhamento de texto com áudio:**
- `ctc-forced-aligner` (BSD-2): bom para áudio longo que já tem transcrição.
- `whisperX` (BSD-2): quando não há transcrição.
- `aeneas` (AGPL-3.0): para áudio lido, limpo.

## Entrevista e conversa

- [Tech Interview Handbook](https://www.techinterviewhandbook.org/) (MIT): banco de perguntas comportamentais e perguntas para fazer ao entrevistador.
- Princípios de liderança da Amazon, para montar um banco de histórias no formato STAR.
- Google Interview Warmup: perguntas por área (só na web).
- [iteslj conversation questions](https://iteslj.org/questions/): centenas de temas para pergunta pessoal e monólogo.
- Temas do IELTS Speaking Part 2 ([ieltsliz](https://ieltsliz.com/ielts-speaking-part-2-topics/)), para o 4/3/2.

## Pronúncia

| Fonte | Conteúdo | Licença |
|---|---|---|
| [CMUdict](https://github.com/cmusphinx/cmudict) | 134 mil palavras, com sílaba tônica | BSD |
| [ipa-dict](https://github.com/open-dict-data/ipa-dict) | IPA americano e britânico. TSV. | MIT |
| [Britfone](https://github.com/JoseLlarena/Britfone) | 16 mil palavras em britânico padrão | MIT |
| kaikki.org | IPA US/UK e áudio de palavras | CC BY-SA (o áudio tem licença por arquivo) |
| [Speech Accent Archive](https://accent.gmu.edu) | Mais de 2.100 falantes lendo o mesmo parágrafo, brasileiros incluídos | CC BY-NC-SA 4.0 |
| [YouGlish](https://youglish.com/) | Uma palavra dita em vídeos reais | Uso livre (web) |

**Receita para os pares mínimos:**
1. Gerar os pares a partir do CMUdict para os contrastes difíceis para brasileiros: i/ɪ, æ/ɛ, u/ʊ, θ vs t/f/s, ð/d, h/r e consoantes finais.
2. Filtrar pela frequência no SUBTLEX-US.
3. Juntar o áudio do kaikki ou do Common Voice.

## Escuta solta (bônus)

| Podcast | Sotaque | Por quê |
|---|---|---|
| [BBC 6 Minute English](https://www.bbc.co.uk/learningenglish/english/features/6-minute-english) | UK | Curto, com transcrição |
| [VOA Learning English](https://learningenglish.voanews.com/) | US | Lento e claro |
| [Luke's English Podcast](https://teacherluke.co.uk/) | UK | Longo, natural, ótimo para escuta solta |
| [ELLLO](https://www.elllo.org/) | Vários | Sotaques do mundo todo |
| Episódios do Changelog | US | A sua área, em conversa real |

## Não confirmado

- Preço atual do English Accent Coach (treino HVPT) e do Daily Dictation.
- Fatia de brasileiros no EFCAMDAT.
- Se o English Vocabulary Profile exige cadastro.
- Futuro das publicações do VOA.
