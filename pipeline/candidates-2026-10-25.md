# Candidatos de podcasts para o fluency-lab (verificado em 2026-10-25)

Método: requisições HTTP reais (curl e Python) aos feeds RSS, às páginas de episódio e aos arquivos de transcrição. Nenhum áudio foi baixado; só metadados dos enclosures e HEAD em 4 episódios do Science Vs. Intervalo mínimo de 1 s entre requisições ao mesmo host. Dados temporários em `/tmp/claude-1000/-home-innervision-Work-tries/8842f12f-8814-4ce6-b31d-c476bf2960e9/scratchpad`.

## Tabela

| Fonte | Área | Qualifica | Episódios | GB total | Transcrições (parcela, local, JS?) | Mapeamento RSS → transcrição | Licença | Notas |
|---|---|---|---|---|---|---|---|---|
| Signals and Threads | Computação | sim | 33 (2020-08 a 2026-10) | 2,09 | ~29 de 33 (~88%); página do episódio em signalsandthreads.com; texto completo no HTML, sem JS; revisada por humanos, com timestamps e nomes | Slug = título sem "with X" em minúsculas e com hífens, em `signalsandthreads.com/<slug>/`; a `<description>` do RSS também traz o link. 28 de 33 batem por slug; os demais precisam do link da descrição | © Jane Street; sem licença aberta declarada | Ativo. Falantes nativos, áudio de estúdio, conversa natural. Vocabulário pesado em finanças e OCaml |
| Elixir Wizards | Computação (Elixir) | sim | 209 (2019-02 a 2026-07) | 12,71 | 173 de 209 (83%); tag `podcast:transcript` no RSS apontando para `.txt` em assets.fireside.fm; texto puro, sem JS; formatação de transcritora profissional, com timestamps `[00:00:07] SUNDIM:` | Direto: tag `<podcast:transcript url>` dentro do `<item>`. Sem transcrição: 36 itens (trailers, bônus, alguns de 2024) | © SmartLogic; sem licença aberta declarada | Última publicação em 2026-07-23 (fim da temporada 15). Anfitriões nativos, convidados internacionais. Mais próximo da rotina do Elixir |
| Short Wave (NPR) | Medicina, química, matemática, ciência geral | sim | 1580 (2019-10 a 2026-10) | 19,03 (11 itens sem length) | 9 de 9 amostrados (2019 a 2026), cerca de 100%; `npr.org/transcripts/<id>` com HTML renderizado no servidor, sem JS (2.000 a 2.700 palavras); transcrição editada | ID = penúltimo segmento do `<link>` (`.../2026/10/23/nx-s1-5985807/slug` dá `transcripts/nx-s1-5985807`; os mais antigos usam ID numérico). 1576 de 1580 links têm esse padrão | "Copyright NPR – For Personal Use Only"; os termos da NPR restringem redistribuição | Ativo. Episódios curtos (~12 a 15 min), fala nativa clara, ritmo ideal para shadowing. Um robots.txt proíbe alguns IDs de transcrição, então use poucas requisições |
| The Joy of Why (Quanta) | Matemática, física, biologia | sim | 77 (2022-03 a 2026-10) | 5,88 | 4 de 5 amostrados pela URL prevista; página do Quanta com texto completo no HTML, sem JS, em formato de roteiro com nomes em maiúsculas (revisado por humanos) | O `<link>` do RSS é play.prx.org (inútil). Slug por título + data: `quantamagazine.org/<título-em-slug>-AAAAMMDD/`; 1 caso de 2022 deu 404 por divergência de data/título. Uma lista seria mais segura | © Quanta Magazine / Simons Foundation; leitura gratuita | Ativo. Episódios longos (35 a 50 min), conversa entre cientistas com Strogatz e Levin, muito natural, vocabulário técnico denso. Feed real: `https://joy.quantamagazine.org/` |
| Distillations (SHI) | Química, medicina, história da ciência | parcial | 373 itens (2007-12 a 2026-10); 144 de 2018 em diante | 12,90 no total; ~8,5 de 2018 em diante | Páginas de 2018 em diante amostradas (6 de 6) têm "Transcript" no HTML (~6.000 a 11.000 palavras), sem JS, "edited for clarity"; antes disso, só notas do episódio. SRT no RSS em apenas 6 itens recentes | Libsyn `<link>` leva ao slug: `sciencehistory.org/stories/distillations-pod/<slug>/`. Os links do RSS são inconsistentes (libsyn, /distillations/podcast/, /innate, ?preview), então use o slug do último segmento e siga os redirecionamentos | Feed declara CC BY-SA | Ativo (temporada "American Vice", 2026). Qualifica só de 2018 em diante. Há trailers e bônus sem transcrição. Fala narrada, de estúdio, muito clara |
| Thinking Elixir | Computação (Elixir) | não | 309 (2020-06 a 2026-06) | 8,35 | 2 de 309 (<1%) no RSS; nenhuma nas páginas `podcast.thinkingelixir.com/<n>` (1, 155, 309 sem "transcript"). As 2 existentes são texto bruto, sem locutor nem timestamp | Número do episódio = `/<n>`, mas não há transcrição para mapear | © Mark Ericksen | Encerrado: o ep. 309 é "The Final Episode" (2026-06-23). Sem transcrições, não serve para shadowing |
| Science Vs (adicionado) | Medicina | parcial | 350 (2016-06 a 2026-10) | ~17 (estimado; RSS sem length; 4 HEAD deram ~23 a 43 kB/s e 198 h de duração) | ~286 de 350 (82%); link "Find our transcript here" na descrição, que redireciona para Google Docs publicado (HTML, ~9.000 palavras, com capítulos e citações); editada por humanos | Regex na `<description>`: `[Tt]ranscript.*https?://` (tinyurl, bit.ly). Depende de redirect e de Google Docs, que é mais frágil | "All rights reserved" (Spotify Studios) | Ativo. Fala americana/australiana rápida, humorada, ótima para medicina. Enclosures passam por chrt.fm (redirects 302) |
| This Podcast Will Kill You (adicionado) | Medicina, epidemiologia | não | 308 (2017-10 a 2026-10) | 22,05 | 307 de 308 via `podcast:transcript` (SRT, VTT, TXT) em api.omny.fm, sem JS; mas é transcrição automática bruta ("Speaker 1/2", sem nomes, inclui anúncios) | Direto pela tag no `<item>` | Copyright iHeart proíbe expressamente "text and data mining ou análise computacional", inclusive para IA | Boa fala, mas a qualidade da transcrição e a cláusula proibindo análise computacional contradizem o uso (alinhamento, drills). Descartar |
| Chemistry World Podcast (adicionado) | Química | não | 79 (2012-01 a 2026-10) | 1,97 | 0 no RSS; página do episódio sem transcrição | Não se aplica | RSC: sem redistribuição sem permissão | Ativo, mas sem transcrições |
| Nature Podcast (adicionado) | Ciência geral, medicina, química | não | 939 (2014-04 a 2026-10) | 29,49 (22 itens sem length) | 0 no RSS; página do artigo sem transcrição; a API do Acast mostra `"transcript":{}` vazio | Não se aplica | © Springer Nature | Ativo, mas sem transcrições |

## Detalhes por fonte

### Signals and Threads
- Feed: `https://feeds.simplecast.com/L9810DOa`. 33 itens, 2020-08-24 a 2026-10-16, soma dos length = 2,09 GB, sem length zerado.
- Páginas verificadas: `https://signalsandthreads.com/the-changing-craft-of-programming/` (22.094 palavras com timestamps `00:29:27`), `.../swapping-the-engine-out-of-a-moving-race-car/` (14.474 palavras, com nomes de falantes "Ron", "Ella"). `.../introducing-signals-threads/` deu 404 (é o trailer).
- Slugs: 28 de 33 batem pelo slug do título; os 5 que falham são o trailer, "More Signals & Threads coming soon!" e três com apóstrofo ou título diferente no site. A página inicial lista 31 slugs.
- 29 descrições do RSS têm link para signalsandthreads.com, o que garante o mapeamento mais seguro.
- Qualidade: conversa de engenheiros nativos (Ron Minsky e convidados), áudio de estúdio, ritmo moderado. Há bastante jargão de finanças e OCaml.

### Elixir Wizards
- Feed: `https://feeds.fireside.fm/smartlogic/rss`. 209 itens, 2019-02-28 a 2026-07-23, 12,71 GB.
- Transcrições: 173 itens têm `podcast:transcript` (`text/plain`). Amostras baixadas (HTTP 200): S7E8 (2022, 49 KB, formato `[00:00:07] SUNDIM: ...`) e o primeiro episódio de 2019 (26 KB, formato `Justus Eapen: ...`, sem timestamps). Os dois formatos diferem, então o parser deve tratar ambos.
- Os 36 itens sem transcrição incluem Betweenisode, teasers, a série "Elixir Internals" de 2019 e dois de 2024 (Daylite e Elixir vs. Roc).
- A página `smartlogic.fireside.fm/<slug>` também tem um botão "Transcript" que aponta para o mesmo `.txt`.
- Qualidade: nativos americanos, conversa com convidados do mundo todo (inclui sotaques de Quênia e Europa); áudio bom.

### Short Wave
- Feed: `https://feeds.npr.org/510351/podcast.xml`. 1580 itens, 2019-10-06 a 2026-10-23, 19,03 GB (11 itens sem length). Sem tag `podcast:transcript`.
- Verificadas (HTTP 200): `https://www.npr.org/transcripts/nx-s1-5985807` (2.597 palavras), `.../1138736318`, `.../765041631`, `.../nx-s1-5887659`, `.../1266983774`, `.../1198908641`, `.../1106399944`, `.../986580131`, `.../826612240`. Todas com transcrição no HTML. Um ID inventado deu 404, como esperado.
- Texto vem com rótulos de falante (Emily Kwong, Regina Barber, Rachel Carson etc.) e é editado pela NPR.
- Qualidade: episódios de 10 a 15 min, fala nativa clara. Cobre medicina (ex.: COVID longa), química, matemática e espaço, então é o melhor equilíbrio de áreas. Atenção ao texto da NPR: "For Personal Use Only".

### The Joy of Why
- O iTunes devolve como feedUrl `https://joy.quantamagazine.org/`, que serve `application/rss+xml` diretamente. 77 itens, 2022-03-17 a 2026-10-15, 5,88 GB.
- Páginas verificadas: `https://www.quantamagazine.org/how-is-science-even-possible-20240620/` (7.110 palavras, "Transcript [Theme plays] STEVEN STROGATZ: ..."), `...-what-does-the-fourth-dimension-actually-look-like-20261001/`, `...can-quantum-gravity-be-created-in-the-lab-20250417/`, `...is-there-math-beyond-the-equal-sign-20230322/` e `...how-do-fungi-keep-the-planet-healthy-20261015/`. Todas HTTP 200, texto completo no HTML (a página tem `story_type: Podcast Transcript`).
- `...why-do-we-die-without-sleep-20220323/` deu 404: o slug do primeiro episódio difere. A busca da API WordPress (`wp-json/wp/v2/search`) não achou os episódios, então o mapeamento exigirá uma lista curada ou a página `quantamagazine.org/podcasts/`.
- Qualidade: conversa entre um matemático (Strogatz) ou astrofísica (Levin) e um pesquisador; muito natural, ritmo rápido, conteúdo difícil.

### Distillations
- Feed: `https://rss.libsyn.com/shows/36404/destinations/94300.xml`. 373 itens (3 sem enclosure), de 2007-12-14 a 2026-10-22, 12,9 GB. Por ano: 2008 tem 52 itens; 2022 só 2; 2023 a 2026 têm 10 a 14 por ano.
- `podcast:transcript` (SRT em static.libsyn.com) existe em só 6 itens de 2025 e 2026; o SRT baixado de "Chlorination Secret" tem 68 KB e boa pontuação.
- Páginas verificadas (HTTP 200, com seção "Transcript"): `.../from-hysteria-to-long-covid-invisible-illnesses/` (9.406 palavras), `.../can-color-heal-us/`, `.../what-causes-alzheimers/` (2021), `.../the-mothers-of-gynecology/` (2023), `.../space-junk/` (2020), `.../fighting-smog-in-los-angeles/` (2018), `/distillations/podcast/black-pills` (redireciona). Já `communicating-chemistry/` (2007) tem só 619 palavras e nenhuma transcrição.
- Os episódios de 2019 e 2020 têm páginas no libsyn só com notas curtas (514 palavras), mas o slug `sciencehistory.org/stories/distillations-pod/<slug>/` tem a transcrição.
- Licença: o campo copyright do feed diz "Creative Commons Attribution-ShareAlike". Não confirmei o texto completo no site.
- Qualidade: narrada e produzida, fala nativa muito clara, mais lenta que conversa livre; mais "radio documentary" que conversa. A área é história da química e da medicina.

### Thinking Elixir
- Feed: `https://feeds.fireside.fm/thinkingelixir/rss`. 309 itens, 2020-06-17 a 2026-06-23, 8,35 GB.
- Só os episódios 220 e 216 têm `podcast:transcript`; a amostra (ep. 220) é texto corrido sem rótulo de falante, aparentemente automático. As páginas `podcast.thinkingelixir.com/1`, `/155` e `/309` (HTTP 200) não têm menção a transcrição, e `/155/transcript` deu 404.
- Série encerrada ("309: The Final Episode"). Desqualificado.

### Science Vs (adicionado)
- Feed: `https://feeds.megaphone.fm/sciencevs`. 350 itens, 2016-06-28 a 2026-10-22; todos com `length="0"`. Estimativa de ~17 GB por duração (198 h) vezes bytes por segundo medidos em 4 HEAD (102,9 MB/2397 s, 44,4 MB/1960 s, 63,7 MB/2480 s, 66,5 MB/2761 s).
- Transcrição: link na descrição ("Find our transcript here: https://tinyurl.com/ScienceVsTestosterone") que redireciona para um Google Docs publicado (`docs.google.com/document/d/e/2PACX-.../pub`, HTTP 200, 9.010 palavras). 286 de 350 descrições têm esse padrão (do ano 2017 até 2026, em torno de 80% a 90% por ano).
- Qualidade: o roteiro é editado e traz citações por capítulo. Fala nativa expressiva, cheia de humor, ritmo rápido. A fragilidade é depender de Google Docs e de links encurtados.

### This Podcast Will Kill You (adicionado)
- Feed Omny: `https://www.omnycontent.com/d/playlist/e73c998e-6e60-432f-8610-ae210140c5b1/.../podcast.rss`. 308 itens, 2017-10-23 a 2026-10-20, 22,05 GB, 40 não são episódios completos.
- Transcrições em `api.omny.fm/orgs/.../clips/<id>/transcript?format=TextWithTimestamps` (HTTP 200, 55 a 68 KB). São automáticas: só "Speaker 1" e "Speaker 2", e entram trechos de anúncio no começo.
- O copyright do feed proíbe "text and data mining or computational analysis" sem consentimento escrito. Isso conflita com alinhamento e geração de drills, então não recomendo.

### Chemistry World Podcast e Nature Podcast (adicionados)
- Chemistry World: `https://rss.libsyn.com/shows/83563/destinations/393838.xml`, 79 itens, 1,97 GB; a página `chemistryworld.libsyn.com/...` não menciona transcrição.
- Nature: `https://feeds.acast.com/public/shows/0185cea5-9e3b-4b82-a887-26f91f92765f`, 939 itens, 29,49 GB; a página `nature.com/articles/d41586-026-03341-3` não traz transcrição e o JSON do Acast tem `"transcript":{}`.
- Ambos não cumprem o critério de transcrição completa. Para química, a área continua fraca: só Distillations (2018 em diante) e partes do Short Wave.

## Recomendação final

Ordem sugerida de adição:
1. **Signals and Threads**: o mais simples (HTML limpo, slug previsível, link no RSS). Seleção inicial: 29 episódios com transcrição, cerca de 1,9 GB.
2. **Short Wave**: cobre medicina, química e matemática com episódios curtos e transcrições com cobertura aparentemente total. Seleção inicial: os 100 mais recentes, cerca de 1,2 GB (média de ~12 MB).
3. **Elixir Wizards**: tema do aluno. Seleção inicial: ~60 episódios mais recentes que tenham `podcast:transcript`, cerca de 3,6 GB (média de ~61 MB).
4. **The Joy of Why** (matemática, mais difícil): 30 episódios mais recentes, cerca de 2,3 GB, com mapeamento manual das URLs.
5. **Distillations** (química e medicina): de 2021 em diante, cerca de 80 episódios, ~4 GB, usando o slug.
6. **Science Vs** só como complemento de medicina, se aceitar a dependência de Google Docs.

Tamanho da primeira leva (itens 1 a 3): cerca de 190 episódios e 6,7 GB. Com os itens 4 e 5, cerca de 300 episódios e 13 GB.

Descartar: Thinking Elixir (encerrado, sem transcrição), This Podcast Will Kill You (transcrição bruta e cláusula contra análise computacional), Chemistry World e Nature Podcast (sem transcrição).

Ressalva geral de licença: nenhuma fonte, exceto talvez Distillations (CC BY-SA), declara permissão de redistribuição. Para uso pessoal e local, guarde só o necessário e não republique áudio ou texto.
