# 09 — Revisão crítica (Fable 5.1, esforço máximo, 2026-10-24)

> Revisão independente das premissas, feita a pedido do usuário. **Nada daqui foi adotado automaticamente.** Cada proposta é decidida com o usuário; o andamento está em [07](07-pontos-em-aberto.md).

## Verificação feita depois da revisão

| Afirmação da revisão | O que a verificação encontrou | Resultado |
|---|---|---|
| "Não localizei Xu & Zeng 2023" | O artigo existe: *Frontiers in Psychology*, 2023, revisão sistemática com 20 estudos ([link](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2023.1026174/full)) | A revisão errou. A citação fica, com o escopo esclarecido. |
| "Não localizei o 67% vs 83% do Whisper" | O número existe ([arXiv 2406.03235](https://arxiv.org/html/2406.03235), ACL 2024): Whisper-Large 67,3%, CTC **treinado com fala de aprendizes** 82,7%, CTC comum 72,3% | O nosso resumo estava enganoso. **Corrigido em [04](04-revisao-e-confianca.md) e [05](05-arquitetura.md).** |
| "O EF SET gratuito não mede fala" | A EF oferece uma [versão de 4 habilidades](https://efset.org/4-skill) grátis, com a fala avaliada por IA | A revisão errou em parte. Mas a fala iria para os servidores da EF, o que esbarra na regra 1: decisão pendente. |
| "`disputed` não está documentado" | A revisão leu os arquivos antes da v0.2, cujo README já documenta o campo | Já resolvido |

---

## Texto da revisão (na íntegra)

Base: README, docs 01–07, golden-set (README, taxonomy, prompt, scripts).

### 1. Inconsistências e regras frágeis

1. **"Erros de ontem" depende do Claude.** O bloco de prioridade 1 nasce da revisão diária (doc 04), mas o app "funciona 100% offline" e os drills já têm gabarito determinístico. Fix: o app gera a fila localmente; o Claude só acrescenta itens de conversa.
2. **Alvo semanal em bloco × "a pista obriga a escolher a forma".** Se a semana inteira é present perfect, nada obriga a escolher. Intercalar estruturas melhora retenção (Nakata & Suzuki 2019; Pan et al. 2019). Fix: 60% alvo da semana, 40% alvos anteriores misturados, desde a semana 2.
3. **Botão PT traduzido ao vivo por um LLM de 4B**, apesar de "nada entra sem revisão": a explicação da regra é onde ensinar errado custa mais. Fix: regras são finitas; pré-traduzir e revisar uma vez; LLM só para texto dinâmico, marcado provisório. O drill PT→EN treina a rota que você quer abandonar: ≤20% dos itens.
4. **EF SET não mede fala.** A versão gratuita mede leitura e escuta ([efset.org](https://efset.org/ef-set-50)). Fix: monólogos mensais com métricas CAF padronizadas e imitação elicitada (Yan et al. 2016).
5. **Regra 1 é ambígua.** "Voz nunca sai" proíbe falar com humanos online? Sem isso, o objetivo nunca é testado. Fix: "gravações e áudio processado por serviços não saem; conversa ao vivo com pessoas é permitida".
6. **Golden set circular.** Doc 04 diz que cada resposta foi conferida em dicionários e corpus; o README diz rótulos de fonte única (Claude) e ainda propõe "medir o Claude". `disputed` existe no score.py, não na documentação. Fix: alinhar textos; validar amostra em gramática de referência; rotular com segunda família de modelo e adjudicar.
7. **Pseudonimização sem modelo de ameaça.** Empresas, cargo, datas e cidade ficam: quasi-identificadores reidentificam; NER em inglês erra nomes brasileiros. Fix: um parágrafo de modelo de ameaça; decisão por categoria; gazetteer de nomes (IBGE).
8. **Métricas confundidas.** "Tempo até começar a falar" com push-to-talk e pista visual mede reação e leitura. "Frases entendidas de primeira" mede inteligibilidade para o Parakeet. Fix: onset do fim da pista ao primeiro frame com voz (VAD); piso de calibração com as 85 gravações e a mesma frase lida pelo Kokoro; pedir repetição só quando a divergência cai no trecho-alvo.
9. **Comparação exata × fala real** (fillers, "she work— she works"): o ouvinte exigente marcará erro em acertos, tão corrosivo quanto o problema inverso. Fix: "trecho-alvo exato, resto tolerante": remover fillers e aceitar a última tentativa completa.
10. **Orçamento incompleto.** Os 90 min não incluem revisão diária, auditoria (20–30 min), nem produzir e revisar conteúdo: "nada entra sem revisão" é revisar 50–100 itens por semana. Conteúdo é o caminho crítico do MVP. Fix: orçar 30 min/semana; "dev só depois da prioridade 1".
11. **Citações.** Não localizei "Xu & Zeng 2023" (use Fu & Li 2022; Li, Zhu & Ellis 2016) nem o "67% vs 83%" do Whisper; a direção é confirmada por Koizumi (LET Chubu) e [LearnerVoice](https://arxiv.org/html/2407.04280).

### 2. Riscos para a aprendizagem

- **Transferência.** Drills mecânicos (trocar pessoa) têm pouca evidência; drills com decisão de sentido têm (DeKeyser 2007; Wong & VanPatten 2003); ACCESS (Gatbonton & Segalowitz 2005) põe a repetição dentro de tarefa comunicativa. Mitigação: medir o gap entre acerto no drill e no 4/3/2 da semana; se persistir 3 semanas, mudar o formato.
- **Proporção.** 10 min/dia de conversa para um objetivo que é conversa; a especificidade da habilidade corta nos dois sentidos. Da semana 5, ≥50% do tempo novo em monólogo e conversa.
- **Fadiga e perfeccionismo.** Sete módulos, 3 h × 7 dias, "certo de primeira" → pouca produção. Errar e receber feedback melhora a aprendizagem (Metcalfe 2017, Annual Review of Psychology). MVP com 2 módulos; aderência como métrica principal do primeiro mês.
- **Sobrecorreção.** Falso positivo do STT + correção obrigatória + repetições. Orçamento de correções por sessão; zero interrupções em tarefas de fluência; interromper só com STTs concordando e detector confiante; autotranscrição (Lynch 2007, ELT Journal): você corrige sua transcrição antes de ver a da IA.
- **Validade.** "Mesma conversa 20×" mede aprendizado do conteúdo; só o tema novo mensal mede transferência. [Tavakoli, Nakatsuhara & Hunter 2020](https://reading-clone.eprints-hosting.org/84796): velocidade separa A2–B2; pausas separam sobretudo A2 do resto. "Pausa no meio da frase separa B1 de B2" está forte demais.
- **Pronúncia na ordem errada.** "th" tem baixa carga funcional (Munro & Derwing 2006, System). Instrução suprassegmental transfere para fala espontânea; segmental, não (Derwing, Munro & Wiebe 1998). HVPT: percepção g≈0,92 pré-pós ([Uchihara, Karas & Thomson 2025](https://www.cambridge.org/core/journals/studies-in-second-language-acquisition/article/high-variability-phonetic-training-hvpt-a-metaanalysis-of-l2-perceptual-training-studies/6ABB8C1F32D88D53EA8D05A4565E76F6)); produção pequena, sem retenção clara ([2024](https://www.cambridge.org/core/product/E38D8F5CE65DC708137B0E95F97C6BC7)). Tonicidade e ritmo desde a semana 1, depois i/ɪ, æ/ɛ, consoantes finais, entoação de perguntas; th por último.

### 3. O que falta

- Planejamento de 1 min antes do 4/3/2 (Foster & Skehan 1996; Ellis 2009), depois sem plano para medir. Mesma tarefa em D0/D1/D7 (Bygate 2001; Lambert, Kormos & Minn 2017: ganhos até ~3 repetições).
- **Chunks** (Wood 2010; Boers et al. 2006): stems de entrevista e de ganho de tempo ("Let me think about that for a second"); drill "começar em 1 s".
- **Imitação elicitada** mensal: TTS lê, você repete após 2 s (Yan et al. 2016).
- **Escuta rápida**: um traço de connected speech por semana com instrução explícita (Field 2008; Cauldwell 2013); micro-ditado de 3–6 palavras de fala espontânea; narrow listening (Krashen 1996) com várias respostas a "tell me about yourself".
- **Entrevista**: banco STAR com retrieval espaçado; follow-ups imprevisíveis do LLM; duração controlada (30–90 s).
- **Linters determinísticos (5ª camada)**: sintaxe de pergunta, -s com sujeito simples, since/for + present simple, have + idade. Alta precisão, sem LLM.

#### Habilidade de perguntas

Base: estágios de Pienemann, Johnston & Brindley 1988 (resumo em Lightbown & Spada): 2 entoação, 3 fronting ("Where you work?"), 4 inversão com cópula/aux em sim/não, 5 inversão com do em wh-, 6 tags, negativas e embutidas. Spada & Lightbown 1999: não se pulam estágios; Mackey 1999: tarefas interativas aceleram. Seus bloqueios estão em 5 e 6.

- **Diagnóstico (10 min)**: lacuna de informação com o LLM; perfil por estágio (emergência = ≥3 contextos lexicais).
- **Progressão.** L1 transformação encadeada (afirmação → sim/não → wh- objeto → wh- sujeito → negativa), gabarito por regra, revisado. L2 pergunta reversa com foco marcado: "I've lived here since **2015**" → how long / since when. L3 polidez: direta → indireta → "I was wondering if…"; tags. L4 lacuna com propósito: o LLM guarda um JSON oculto (time, stack, on-call); você pergunta até preencher o formulário, depois 4/3/2 do mesmo. L5 chunks de esclarecimento cronometrados ("Sorry, did you say X or Y?"); valem mais que "perguntas para a empresa", porque na entrevista você esclarece muito mais do que entrevista. L6 inversão de papéis.
- **Correção.** Drills: gabarito + linter. Conversa: linter imediato só para sintaxe de pergunta; LLM provisório. O "do" fraco /də/ é stt_risk: rescoring acústico de duas hipóteses no CTC (loss de "Do you work" vs "You work"), padrão em CAPT (Witt & Young 2000).
- **Medir.** Acurácia por tipo e estágio; onset; % de perguntas bem formadas na conversa livre (linter); perguntas/min na inversão de papéis; formulários completos; depois, entoação via parselmouth.

### 4. IA local com Ollama, em ordem

1. **Modelo.** Base `qwen3:4b-instruct-2507-q4_K_M` (2,5 GB, texto, sem thinking). `qwen3.5:4b` ocupa 3,3 GB em q4_K_M porque embute encoder de visão e vocabulário de 248k ([card](https://huggingface.co/Qwen/Qwen3.5-4B), [tags](https://ollama.com/library/qwen3.5/tags)); em 4 GB tende a transbordar para CPU (confira em `ollama ps`); pensa por padrão e não aceita `/nothink`, use `think: false` ([docs](https://docs.ollama.com/capabilities/thinking)). `qwen3.5:2b-q4_K_M` (1,9 GB) como pista rápida. KV do 4B-2507 em f16 ≈ 144 KiB/token: 4k = 576 MiB, 8k = 1,1 GiB. Fique em `num_ctx` 4096 ou `OLLAMA_KV_CACHE_TYPE=q8_0`, que exige flash attention; confira no log se ativa na Pascal ([FAQ](https://docs.ollama.com/faq), [GPU](https://docs.ollama.com/gpu)). CPU: `qwen3.5:9b` q4_K_M para o relatório assíncrono (meça tok/s).
2. **Quantização.** Q4_K_M; Q8 de 4B (4,3 GB) não cabe; 4B-Q4 vence 2B-Q8.
3. **JSON.** `format` com JSON Schema, schema repetido no prompt, temperatura 0 ([docs](https://docs.ollama.com/capabilities/structured-outputs)). Enum fechado para `type` com `none`; chaves na ordem de raciocínio (`quote` → `type` → `correction`); `num_predict` limitado; sem penalidade de repetição em saída estruturada.
4. **Prompt.** Uma tarefa por chamada; instruções curtas e positivas; exemplo no formato exato; entrada por último; prefixo byte-idêntico entre chamadas para reaproveitar cache (meça `prompt_eval_duration`: ~1.200 tokens a frio custam segundos na 1050 Ti e derrubam o "0,8–1,5 s" do doc 05). O prompt atual, 18 tipos sem exemplos, é longo para 4B.
5. **Few-shot.** 6–10 exemplos, metade corretos (inclusive armadilhas), balanceados, último rótulo alternando (viés de maioria e recência, Zhao et al. 2021). Nunca itens do golden set.
6. **Amostragem.** Detecção e correção: temperature 0, seed fixo. Conversa: 0,7 / top_p 0,8 / top_k 20 / min_p 0 (Qwen, modo não-pensante); presence_penalty só se repetir.
7. **Autoconsistência** (Wang et al. 2022): k=3 a 0,7, voto em `has_error` e `corrected` normalizado, só no relatório. Na hora: dois modelos de famílias diferentes concordam (qwen + gemma3:4b ou GECToR); senão, provisório.
8. **Separar.** (a) detecção binária + tipo; (b) correção devolve só a frase, e spans e tipos saem de alinhamento tipo ERRANT (Bryant et al. 2017): "spans inventados" somem; (c) explicação = `rule_id` de biblioteca revisada, nunca gerada ao vivo. Segunda opinião em CPU: GECToR (Omelianchuk et al. 2020) ou CoEdIT, edição mínima em <1 s. LLMs tendem a reescritas fluentes e não superam GEC supervisionado em edição mínima ([Davis et al. 2024](https://arxiv.org/abs/2401.07702)).
9. **Regressão.** Toda mudança roda o mesmo serviço Python do app; grava digest do modelo, hash de prompt e schema, seed; IC de Wilson; McNemar pareado; split dev/test por pares; variantes ruidosa e pós-STT.
10. **Fine-tuning: não agora.** Triton exige CC 8.0+ ([triton](https://github.com/triton-lang/triton)); Unsloth exige 7.0 e diz que GTX 10xx "funciona, mas é lento" ([requisitos](https://www.unsloth.ai/docs/get-started/fine-tuning-for-beginners/unsloth-requirements)); e não há dados rotulados (o golden set é teste, não treino). Kaggle/Colab com texto pseudonimizado é grátis e não envia voz, mas é um terceiro novo: decisão de política. ROI maior: biblioteca de regras, few-shot por tema, linters, GEC especializado. Nada acima manda áudio para fora.

### 5. Conjunto de referência

- Itens limpos (maiúsculas, pontuação) ≠ saída de STT (minúsculas, fillers, repetições): o corretor é medido na distribuição errada. Gerar variante ruidosa e encadear as 85 gravações: STT → corretor.
- `context` e `intended_pt` dão ao corretor o que o app não terá na conversa livre; pontuar nas duas condições.
- Distribuição de tipos vem da literatura, não dos seus erros; `subject` e `there_be` com 2 itens não medem nada. v0.2 reponderada com um mês de transcrições reais; ≥40 itens de pergunta com armadilhas corretas ("Who do you work for?"); itens multi-turno.
- Com 116 erros, cobertura tem ±9 p.p. a 95%; sem IC e teste pareado, ajustes de prompt viram ruído.
- `score.py`: `per_type` depende de citar span (penaliza quem cita mal, não quem erra); `unsafe` conta alternativa válida fora de `accepted` e ignora o falso negativo, que na sua filosofia confirma o erro. `score_stt.py`: `verbatim` da frase inteira zera "erro mantido" por qualquer erro não relacionado e "2020" vs "twenty twenty" infla WER: medir no span e normalizar números.

### 6. Top 10

| Mudança | Impacto | Esforço | Quando |
|---|---|---|---|
| Fila "erros de ontem" gerada localmente; Claude só complementa | alto | baixo | agora |
| Reescrever regra 1 e pré-traduzir as regras (botão PT sem LLM) | alto | baixo | agora |
| Intercalar alvos (60/40) e exigir decisão de sentido em cada item | alto | baixo | agora |
| Trocar EF SET por monólogos CAF + imitação elicitada (pausa ≥250 ms, onset por VAD) | alto | médio | agora |
| Harness de regressão = serviço do app; metadados, IC, McNemar, variante ruidosa | alto | médio | agora |
| Reordenar pronúncia por carga funcional e prosódia; th depois | médio | baixo | agora |
| Correção em 3 chamadas + spans por alinhamento + biblioteca de regras | alto | médio | MVP |
| "Span exato, resto tolerante" + rescoring acústico de duas hipóteses | alto | médio | MVP |
| Drills de pergunta L1–L3 + linter (são drills: cabem no MVP) | alto | médio | MVP |
| Autotranscrição e orçamento de correções por sessão | médio | baixo | MVP |
