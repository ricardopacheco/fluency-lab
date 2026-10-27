# Revisão do conjunto de referência

Gerado por `python/fluency/golden_set/render.py`. Não edite à mão.

## present

_Present simple and continuous, third-person -s, do/does_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-001 | He work from home on Fridays. |  | `agreement`: work → works | With he/she/it, the present simple verb takes -s: he works. |
| GS-002 | He works from home on Fridays. |  | ✅ correta |  |
| GS-003 | She don't like long meetings. |  | `agreement`: don't → doesn't / does not | With he/she/it, the present simple negative uses doesn't. |
| GS-004 | She doesn't like long meetings. |  | ✅ correta |  |
| GS-005 | Where you work? |  | `auxiliary`: you → do you | Present simple questions with ordinary verbs need do/does before the subject: Where do you work? (Not with be: Where are you?) |
| GS-006 | Where do you work? |  | ✅ correta |  |
| GS-007 | What means this word? |  | `auxiliary`: means this word → does this word mean | When the question word is the object, use do/does + subject + base verb: What does it mean? |
| GS-008 | What does this word mean? |  | ✅ correta |  |
| GS-009 | Does she works on weekends? |  | `verb_form`: works → work | After does/did, use the base form of the verb: Does she work? |
| GS-010 | Does she work on weekends? |  | ✅ correta |  |
| GS-011 | I am agree with you. |  | `verb_form`: am agree → agree | Agree is a verb, not an adjective: I agree, not I am agree. |
| GS-012 | I agree with you. |  | ✅ correta |  |
| GS-013 | I no like spicy food. |  | `negation`: no like → don't like / do not like | Present simple negatives use don't/doesn't + base verb: I don't like. |
| GS-014 | I don't like spicy food. |  | ✅ correta |  |
| GS-015 | I'm working on a new feature this week. |  | ✅ correta | Nota: Present continuous for a temporary situation. |
| GS-016 | People is very friendly here. |  | `agreement`: is → are | People is plural: people are. |
| GS-017 | People are very friendly here. |  | ✅ correta |  |
| GS-018 | Everybody are waiting for you. |  | `agreement`: are → is | Everybody, everyone and nobody take a singular verb: everybody is. |
| GS-019 | Everybody is waiting for you. |  | ✅ correta |  |
| GS-020 | My sister live in Canada. |  | `agreement`: live → lives | With he/she/it, the present simple verb takes -s: my sister lives. |
| GS-021 | My sister lives in Canada. |  | ✅ correta |  |

## past

_Past simple, irregular verbs, did_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-022 | Yesterday I go to the gym. | You are answering the question: What did you do yesterday? | `verb_tense`: go → went | Use the past simple for finished actions at a past time (yesterday, last week). |
| GS-023 | Yesterday I went to the gym. | You are answering the question: What did you do yesterday? | ✅ correta |  |
| GS-024 | I didn't went to the meeting. |  | `verb_form`: went → go | After didn't, use the base form: didn't go. |
| GS-025 | I didn't go to the meeting. |  | ✅ correta |  |
| GS-026 | Did you saw my email? |  | `verb_form`: saw → see | After did, use the base form: Did you see...? |
| GS-027 | Did you see my email? |  | ✅ correta |  |
| GS-028 | I didn't understood the question. |  | `verb_form`: understood → understand | After didn't, use the base form: didn't understand. |
| GS-029 | I didn't understand the question. |  | ✅ correta |  |
| GS-030 | We finish the project last month. |  | `verb_tense`: finish → finished | Past simple for a finished action at a past time (last month): finished. Here -ed sounds like /t/. |
| GS-031 | We finished the project last month. |  | ✅ correta |  |
| GS-032 | I have finished it yesterday. |  | `verb_tense`: have finished → finished | With a finished past time (yesterday), use the past simple, not the present perfect. |
| GS-033 | I finished it yesterday. |  | ✅ correta |  |
| GS-034 | I have been in London last year. |  | `verb_tense`: have been → was | With last year (finished time), use the past simple: I was in London last year. |
| GS-035 | I was in London last year. |  | ✅ correta |  |
| GS-036 | I losed my keys. |  | `verb_form`: losed → lost | Lose is irregular: lose - lost - lost. |
| GS-037 | I lost my keys. |  | ✅ correta |  |
| GS-038 | Did you already eat? | Variedade: US | ✅ correta | Nota: In American English the past simple with already/just/yet is standard. British English prefers 'Have you eaten yet?'<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/already), [2](https://www.oxfordlearnersdictionaries.com/definition/american_english/already) |
| GS-039 | I just finished the report. | Variedade: US | ✅ correta | Nota: In American English the past simple with just is standard. British English prefers 'I've just finished the report.'<br>Fontes: [1](https://learnenglish.britishcouncil.org/free-resources/grammar/b1-b2/british-english-american-english) |
| GS-040 | She buyed a new laptop. |  | `verb_form`: buyed → bought | Buy is irregular: buy - bought - bought. |
| GS-041 | She bought a new laptop. |  | ✅ correta |  |
| GS-042 | Where you went last weekend? |  | `auxiliary`: you went → did you go | Past simple questions need did + subject + base verb: Where did you go? |
| GS-043 | Where did you go last weekend? |  | ✅ correta |  |

## present_perfect

_Present perfect vs past simple, since/for_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-044 | I work here since 2020. | You started working at this company in 2020 and you still work there. | `verb_tense`: I work → I've worked / I've been working / I have worked / I have been working | Use the present perfect (have + past participle) for something that started in the past and is still true, with since/for. |
| GS-045 | I've worked here since 2020. | You started working at this company in 2020 and you still work there. | ✅ correta |  |
| GS-046 | I know him for ten years. | You met him ten years ago and you are still friends. | `verb_tense`: I know → I've known / I have known | With for/since and a situation that is still true, use the present perfect: I've known him for ten years. |
| GS-047 | I've known him for ten years. | You met him ten years ago and you are still friends. | ✅ correta |  |
| GS-048 | I study English since two years. | You started studying English two years ago and you still study it. | `verb_tense`: I study → I've been studying / I've studied<br>`preposition`: since → for | Use the present perfect (continuous) for an activity that started in the past and continues now.<br>for + a period of time (two years); since + a starting point (2023). |
| GS-049 | I've been studying English for two years. | You started studying English two years ago and you still study it. | ✅ correta |  |
| GS-050 | It's five years that I work with Elixir. | You started working with Elixir five years ago and you still do. · PT: Faz cinco anos que trabalho com Elixir. | `structure`: It's five years that I work with Elixir → I've been working with Elixir for five years / I've worked with Elixir for five years | Portuguese 'faz X anos que...' becomes the present perfect + for: I've been working with Elixir for five years. |
| GS-051 | I've been working with Elixir for five years. | You started working with Elixir five years ago and you still do. | ✅ correta |  |
| GS-052 | How long time do you work here? | You want to know how much time has passed since your colleague started working here. They still work here. | `structure`: How long time do you work → How long have you worked / How long have you been working | Ask about duration with How long + present perfect: How long have you been working here? |
| GS-053 | How long have you been working here? | You want to know how much time has passed since your colleague started working here. They still work here. | ✅ correta |  |
| GS-054 | I'm living in São Paulo since 2015. | You moved to São Paulo in 2015 and you still live there. | `verb_tense`: I'm living → I've lived / I've been living | With since/for and a situation that is still true, use the present perfect, not the present continuous. |
| GS-055 | I've lived in São Paulo since 2015. | You moved to São Paulo in 2015 and you still live there. | ✅ correta |  |
| GS-056 | I've been to Japan twice. |  | ✅ correta | Nota: Present perfect for life experience, with no specific time. |
| GS-057 | Have you ever went to Canada? |  | `verb_form`: went → been / gone | The present perfect uses the past participle: have been / have gone, not have went. |
| GS-058 | Have you ever been to Canada? |  | ✅ correta |  |
| GS-059 | I didn't see him since Monday. |  | `verb_tense`: didn't see → haven't seen | Since + a starting point needs the present perfect: I haven't seen him since Monday. |
| GS-060 | I haven't seen him since Monday. |  | ✅ correta |  |
| GS-061 | This is the first time I visit this city. | Avançado | `verb_tense`: I visit → I've visited / I've been to / I have visited | After 'This is the first time', use the present perfect: the first time I've visited.<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/present-perfect-simple-i-have-worked) |
| GS-062 | This is the first time I've visited this city. | Avançado | ✅ correta |  |
| GS-063 | She has been working remotely since the pandemic. |  | ✅ correta |  |

## future

_will, going to, present for future, time and if clauses_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-064 | I'll call you when I will arrive. |  | `verb_tense`: will arrive → arrive / get there | After when/after/as soon as about the future, use the present simple: when I arrive. |
| GS-065 | I'll call you when I arrive. |  | ✅ correta |  |
| GS-066 | I will to call the client tomorrow. |  | `verb_form`: will to call → will call | After will (and other modals), use the base verb without to. |
| GS-067 | I'll call the client tomorrow. |  | ✅ correta |  |
| GS-068 | I'm meeting the client tomorrow at ten. |  | ✅ correta | Nota: Present continuous for fixed arrangements. |
| GS-069 | We're going to release the new version next week. |  | ✅ correta |  |
| GS-070 | Next week I going to start a new project. |  | `auxiliary`: I going → I'm going / I am going | Going to needs the verb be: I'm going to start. |
| GS-071 | Next week I'm going to start a new project. |  | ✅ correta |  |
| GS-072 | If it will rain, we'll stay home. |  | `verb_tense`: will rain → rains | In an if-clause about the future, use the present simple: If it rains, we'll stay home. |
| GS-073 | If it rains, we'll stay home. |  | ✅ correta |  |

## prepositions

_Prepositions of time and place, dependent prepositions_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-074 | We have a meeting in Monday. |  | `preposition`: in Monday → on Monday | Use on with days and dates: on Monday, on March 3rd. |
| GS-075 | We have a meeting on Monday. |  | ✅ correta |  |
| GS-076 | I was born in March 3rd. |  | `preposition`: in March 3rd → on March 3rd | Use on with specific dates (on March 3rd) and in with months or years (in March, in 1994). |
| GS-077 | I was born on March 3rd. |  | ✅ correta |  |
| GS-078 | I'll see you in 3 p.m. |  | `preposition`: in 3 p.m. → at 3 p.m. | Use at with clock times: at 3 p.m. |
| GS-079 | I'll see you at 3 p.m. |  | ✅ correta |  |
| GS-080 | I arrived to the office at nine. | ⚖️ Disputado (fora da pontuação) | `preposition`: arrived to → arrived at / got to | Arrive at a place (a building, the office) and arrive in a city or country, not arrive to.<br>Nota: Sources disagree: Cambridge marks 'arrive to' as wrong; Merriam-Webster reports it rising in American usage without calling it an error. 'Arrive at' is the safe standard.<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/arrive), [2](https://www.merriam-webster.com/grammar/arrive-at-vs-arrive-to-usage) |
| GS-081 | I arrived at the office at nine. |  | ✅ correta |  |
| GS-082 | I go to home after work. |  | `preposition`: go to home → go home | After go/come/get, home works like an adverb: go home, not go to home. |
| GS-083 | I go home after work. |  | ✅ correta |  |
| GS-084 | It depends of the client. |  | `preposition`: depends of → depends on | Depend takes on: it depends on the client. |
| GS-085 | It depends on the client. |  | ✅ correta |  |
| GS-086 | I'm married with a teacher. |  | `preposition`: married with → married to | Be married to someone, not married with.<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/marry-and-divorce) |
| GS-087 | I'm married to a teacher. |  | ✅ correta |  |
| GS-088 | Let's discuss about the new feature. |  | `preposition`: discuss about → discuss / talk about | Discuss takes a direct object (discuss the feature); talk takes about.<br>Fontes: [1](https://www.oxfordlearnersdictionaries.com/definition/english/discuss) |
| GS-089 | Let's discuss the new feature. |  | ✅ correta |  |
| GS-090 | I'm very interested on AI. |  | `preposition`: interested on → interested in | Be interested in something. |
| GS-091 | I'm very interested in AI. |  | ✅ correta |  |
| GS-092 | I need to wait the bus. |  | `preposition`: wait the bus → wait for the bus | Wait for someone or something. |
| GS-093 | I need to wait for the bus. |  | ✅ correta |  |
| GS-094 | See you at the weekend. | Variedade: UK | ✅ correta | Nota: British English: at the weekend. American English: on the weekend. Both are correct.<br>Fontes: [1](https://www.britannica.com/dictionary/eb/qa/Over-the-weekend-on-the-weekend-at-the-weekend), [2](https://languagelog.ldc.upenn.edu/nll/?p=10702) |
| GS-095 | Who did you talk to? |  | ✅ correta | Nota: Ending a question with a preposition is normal in English. |
| GS-096 | I'm going to the beach in the weekend. |  | `preposition`: in the weekend → on the weekend / at the weekend / this weekend | American English says on the weekend; British English says at the weekend.<br>Nota: 'In the weekend' is reported in New Zealand English (weakly sourced); it is nonstandard in US and UK English.<br>Fontes: [1](https://www.britannica.com/dictionary/eb/qa/Over-the-weekend-on-the-weekend-at-the-weekend), [2](https://languagelog.ldc.upenn.edu/nll/?p=10702) |
| GS-097 | I'm thinking in changing jobs. | PT: Estou pensando em mudar de emprego. | `preposition`: thinking in → thinking about / thinking of | Think about/of doing something, not think in. |
| GS-098 | I'm thinking about changing jobs. | PT: Estou pensando em mudar de emprego. | ✅ correta |  |
| GS-099 | I'm responsible of the backend. |  | `preposition`: responsible of → responsible for | Be responsible for something. |
| GS-100 | I'm responsible for the backend. |  | ✅ correta |  |
| GS-101 | This book is different of the movie. |  | `preposition`: different of → different from / different than / different to | Different from works in both varieties; different than is common in American English and different to in British English.<br>Fontes: [1](https://www.merriam-webster.com/grammar/different-from-or-different-than), [2](https://dictionary.cambridge.org/grammar/british-grammar/different-from-different-to-or-different-than) |
| GS-102 | This book is different from the movie. |  | ✅ correta |  |
| GS-103 | I'm in the office until six. |  | ✅ correta |  |

## verb_patterns

_-ing vs to-infinitive, object + infinitive_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-104 | She explained me the problem. |  | `verb_pattern`: explained me the problem → explained the problem to me | Explain something to someone, not explain someone something. |
| GS-105 | She explained the problem to me. |  | ✅ correta |  |
| GS-106 | I want that you review my code. |  | `verb_pattern`: want that you review → want you to review | Want + person + to + verb: I want you to review it. |
| GS-107 | I want you to review my code. |  | ✅ correta |  |
| GS-108 | I look forward to hear from you. |  | `verb_pattern`: to hear → to hearing | In look forward to, to is a preposition, so it takes -ing: look forward to hearing. |
| GS-109 | I look forward to hearing from you. |  | ✅ correta |  |
| GS-110 | I enjoy to work with data. |  | `verb_pattern`: to work → working | Enjoy is followed by -ing: enjoy working. |
| GS-111 | I enjoy working with data. |  | ✅ correta |  |
| GS-112 | She suggested me to use Docker. | Avançado | `verb_pattern`: suggested me to use → suggested that I use / suggested I use / suggested using / suggested that I should use | Suggest + -ing, or suggest (that) + person + base verb (British English also: should + verb), not suggest me to.<br>Fontes: [1](https://english-at-home.com/grammar/using-the-subjunctive-form-in-english/) |
| GS-113 | She suggested that I use Docker. | Avançado | ✅ correta |  |
| GS-114 | I'm used to work late. | Working late is normal for you now; it doesn't bother you. · Avançado | `verb_pattern`: used to work → used to working | Be used to + -ing means be accustomed to: I'm used to working late. (Used to + verb is a past habit.)<br>Fontes: [1](https://dictionary.cambridge.org/us/grammar/british-grammar/word-choice-used-to-and-be-used-to) |
| GS-115 | I'm used to working late. | Working late is normal for you now; it doesn't bother you. · Avançado | ✅ correta |  |
| GS-116 | Can you help me to fix this bug? |  | ✅ correta | Nota: Help + object + (to) + verb: both 'help me fix' and 'help me to fix' are correct.<br>Fontes: [1](https://dictionaryblog.cambridge.org/2015/11/03/protest-the-cuts/) |
| GS-117 | Let me to explain. |  | `verb_pattern`: to explain → explain | Let + person + base verb, without to: let me explain. |
| GS-118 | Let me explain. |  | ✅ correta |  |
| GS-119 | I stopped to smoke two years ago. | PT: Parei de fumar há dois anos. | `verb_pattern`: to smoke → smoking | Stop + -ing means quit an activity (stopped smoking). Stop + to + verb means stop in order to do something. |
| GS-120 | I stopped smoking two years ago. | PT: Parei de fumar há dois anos. | ✅ correta |  |
| GS-277 | I went to the store for buy milk. |  | `verb_pattern`: for buy → to buy | Purpose (para + verb) = to + verb: I went to the store to buy milk. |
| GS-278 | I went to the store to buy milk. |  | ✅ correta |  |

## modals

_can, must, should, have to, polite requests_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-121 | He can speaks three languages. |  | `verb_form`: speaks → speak | After can (and other modals), use the base verb: can speak. |
| GS-122 | He can speak three languages. |  | ✅ correta |  |
| GS-123 | I must to finish this today. |  | `verb_form`: must to finish → must finish / have to finish / need to finish | Must is followed by the base verb, without to: must finish (or have to finish). |
| GS-124 | I have to finish this today. |  | ✅ correta |  |
| GS-125 | Can you to send me the link? |  | `verb_form`: to send → send | After can, use the base verb without to. |
| GS-126 | Can you send me the link? |  | ✅ correta |  |
| GS-127 | You should to rest more. |  | `verb_form`: should to rest → should rest | After should, use the base verb without to. |
| GS-128 | You should rest more. |  | ✅ correta |  |
| GS-129 | Could you repeat that, please? |  | ✅ correta |  |
| GS-130 | Would you mind sharing your screen? |  | ✅ correta |  |
| GS-131 | Would you mind to share your screen? |  | `verb_pattern`: to share → sharing | Would you mind is followed by -ing: Would you mind sharing...? |
| GS-132 | We don't must use the old API. | Using the old API is not necessary; it is optional. | `auxiliary`: don't must → don't have to / don't need to / needn't | Must has no do-form. Not necessary = don't have to / don't need to. (Mustn't = it is forbidden.) |
| GS-133 | We don't have to use the old API. | Using the old API is not necessary; it is optional. | ✅ correta |  |

## connectors

_because, so, although, despite, while_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-134 | Because I was tired, so I went to bed early. | PT: Como eu estava cansado, então fui dormir cedo. | `structure`: so I → I | Use because or so in the sentence, not both: Because I was tired, I went to bed early. / I was tired, so I went to bed early. |
| GS-135 | I was tired, so I went to bed early. |  | ✅ correta |  |
| GS-136 | Although it was late, but we kept working. | Avançado | `structure`: but we → we | Use although or but, not both in the same sentence. |
| GS-137 | Although it was late, we kept working. | Avançado | ✅ correta |  |
| GS-138 | Despite of the rain, we went out. | Avançado | `preposition`: Despite of → Despite / In spite of | Despite has no of; in spite of has of.<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/in-spite-of-and-despite) |
| GS-139 | Despite the rain, we went out. | Avançado | ✅ correta |  |
| GS-140 | I called her because I needed help. |  | ✅ correta |  |
| GS-141 | While I was cooking, the phone rang. |  | ✅ correta | Nota: Past continuous for the longer action, past simple for the short one. |
| GS-142 | I'll wait you here until you finish. |  | `preposition`: wait you → wait for you | Wait for someone. |
| GS-143 | I'll wait for you here until you finish. |  | ✅ correta |  |

## calques

_Portuguese structures: missing subject, 'have' for existence, age and feelings_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-144 | Is raining a lot today. | You are telling a friend about the weather today. | `subject`: Is → It's / It is | English sentences need a subject; for weather, use it: It's raining. |
| GS-145 | It's raining a lot today. | You are telling a friend about the weather today. | ✅ correta |  |
| GS-146 | Is very hot in Rio. | You are describing the weather in Rio. | `subject`: Is → It's / It is | Use it as the subject for weather and temperature: It's very hot. |
| GS-147 | It's very hot in Rio. | You are describing the weather in Rio. | ✅ correta |  |
| GS-148 | Have many people in the office today. | You are telling a colleague what you see in the office today. · PT: Tem muita gente no escritório hoje. | `there_be`: Have → There are / We have | For existence, use there is/there are, not have. |
| GS-149 | There are many people in the office today. | You are telling a colleague what you see in the office today. · PT: Tem muita gente no escritório hoje. | ✅ correta |  |
| GS-150 | Has a bug in this function. | You are telling a colleague what you found while reviewing the code. | `there_be`: Has → There's / There is | For existence, use there is/there are: There's a bug in this function. |
| GS-151 | There's a bug in this function. | You are telling a colleague what you found while reviewing the code. | ✅ correta |  |
| GS-152 | I have 30 years. |  | `be_have`: have 30 years → am 30 / am 30 years old | Age uses be: I'm 30 (years old). |
| GS-153 | I'm 30 years old. |  | ✅ correta |  |
| GS-154 | I have hunger. | PT: Estou com fome. | `be_have`: have hunger → am hungry | Feelings like hunger and cold use be + adjective: I'm hungry, I'm cold. |
| GS-155 | I'm hungry. | PT: Estou com fome. | ✅ correta |  |
| GS-156 | I have cold. | PT: Estou com frio. | `be_have`: have cold → am cold | Feeling cold is be cold: I'm cold. (I have a cold = estou resfriado.) |
| GS-157 | I'm cold. | PT: Estou com frio. | ✅ correta |  |
| GS-158 | I have a cold. | PT: Estou resfriado. | ✅ correta | Nota: A cold = resfriado. This sentence is correct. |
| GS-259 | I'm with a headache. | PT: Estou com dor de cabeça. | `be_have`: I'm with → I have / I've got | Estar com + pain or illness = have: I have a headache. |
| GS-260 | I have a headache. | PT: Estou com dor de cabeça. | ✅ correta |  |
| GS-261 | I'm with hurry. | PT: Estou com pressa. | `structure`: with hurry → in a hurry | Estar com pressa = be in a hurry. |
| GS-262 | I'm in a hurry. | PT: Estou com pressa. | ✅ correta |  |
| GS-271 | I moved here has two years. | PT: Me mudei para cá há dois anos. | `structure`: has two years → two years ago | Há + time, for a finished past event = time + ago: two years ago. |
| GS-272 | I moved here two years ago. | PT: Me mudei para cá há dois anos. | ✅ correta |  |

## articles

_a/an/the and zero article_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-159 | I'm developer. |  | `article`: developer → a developer | Use a/an with a singular job or role: I'm a developer. |
| GS-160 | I'm a developer. |  | ✅ correta |  |
| GS-161 | The life is short. |  | `article`: The life → Life | No article for things in general: Life is short. |
| GS-162 | Life is short. |  | ✅ correta |  |
| GS-163 | She is an engineer at the Google. |  | `article`: the Google → Google | No article before most company names: at Google. |
| GS-164 | She is an engineer at Google. |  | ✅ correta |  |
| GS-165 | He is a honest person. |  | `article`: a honest → an honest | Use an before a vowel sound: an honest person (the h is silent). |
| GS-166 | He is an honest person. |  | ✅ correta |  |
| GS-167 | I play the guitar. |  | ✅ correta | Nota: Both 'play the guitar' and 'play guitar' are correct.<br>Fontes: [1](https://www.collinsdictionary.com/us/dictionary/english/play-guitar) |
| GS-168 | When I was child, I played soccer every day. |  | `article`: child → a child | Use a/an with a singular countable noun: when I was a child. |
| GS-169 | When I was a child, I played soccer every day. |  | ✅ correta |  |

## nouns

_Plural and uncountable nouns_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-170 | I have many informations about the project. |  | `noun_number`: many informations → a lot of information / lots of information | Information is uncountable: no plural; use a lot of / some. |
| GS-171 | I have a lot of information about the project. |  | ✅ correta |  |
| GS-172 | He gave me some good advices. |  | `noun_number`: advices → advice | Advice is uncountable: some advice, a piece of advice. |
| GS-173 | He gave me some good advice. |  | ✅ correta |  |
| GS-174 | I have two childrens. |  | `noun_number`: childrens → children | Children is already plural: one child, two children. |
| GS-175 | I have two children. |  | ✅ correta |  |
| GS-176 | I need an information. |  | `noun_number`: an information → some information / information / a piece of information | Information is uncountable: no a/an. Say some information or a piece of information. |
| GS-177 | We need more evidences. |  | `noun_number`: evidences → evidence | Evidence is uncountable: more evidence.<br>Nota: Count use ('evidences') occurs in Indian English and in the old sense 'signs'; in the sense 'proof' evidence is uncountable.<br>Fontes: [1](https://dictionary.cambridge.org/dictionary/english/evidence) |

## pronouns

_his/her/their_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-178 | Maria came with his husband. | Maria came to the party with the man she is married to. | `pronoun`: his → her | His/her agree with the owner, not with the thing: Maria → her husband. (In Portuguese, seu/sua agrees with the thing.) |
| GS-179 | Maria came with her husband. | Maria came to the party with the man she is married to. | ✅ correta |  |
| GS-180 | My brother lives with her girlfriend. | Your brother has a girlfriend and they live together. | `pronoun`: her → his | Use his for a male owner: my brother → his girlfriend. |
| GS-181 | My brother lives with his girlfriend. | Your brother has a girlfriend and they live together. | ✅ correta |  |
| GS-182 | The team presented his results. | The results belong to the team. | `pronoun`: his → their / its | For a group, use their (or its): the team presented their results.<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/nouns-singular-and-plural) |
| GS-183 | The team presented their results. | The results belong to the team. | ✅ correta |  |
| GS-184 | Everyone has their own opinion. |  | ✅ correta | Nota: Singular they is standard. |
| GS-314 | Yes, I like. | Your colleague asked: Do you like the new design? | `pronoun`: like → like it | Verbs like like, see and need need an object in English, even when Portuguese drops it: Yes, I like it. (Or: Yes, I do.) |
| GS-315 | Yes, I like it. | Your colleague asked: Do you like the new design? | ✅ correta |  |

## word_order

_Indirect questions, adverbs, adjectives_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-185 | Do you know where is the meeting room? |  | `word_order`: where is the meeting room → where the meeting room is | In indirect questions, use statement word order: Do you know where the room is? |
| GS-186 | Do you know where the meeting room is? |  | ✅ correta |  |
| GS-187 | Can you tell me what time is it? |  | `word_order`: what time is it → what time it is | In indirect questions, use statement word order: what time it is. |
| GS-188 | Can you tell me what time it is? |  | ✅ correta |  |
| GS-189 | I speak very well English. |  | `word_order`: speak very well English → speak English very well / speak very good English | Don't put an adverb between the verb and its object: speak English very well. |
| GS-190 | I speak English very well. |  | ✅ correta |  |
| GS-191 | I go always to the gym. |  | `word_order`: go always → always go | Frequency adverbs go before the main verb (I always go) and after be (I'm always late). |
| GS-192 | I always go to the gym. |  | ✅ correta |  |
| GS-193 | I have a car red. |  | `word_order`: a car red → a red car | Adjectives go before the noun: a red car. |
| GS-194 | I have a red car. |  | ✅ correta |  |

## comparison

_Comparatives_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-195 | This solution is more easy. |  | `comparison`: more easy → easier | Short adjectives and adjectives ending in -y take -er: easy → easier. |
| GS-196 | This solution is easier. |  | ✅ correta |  |
| GS-197 | My new laptop is more better than the old one. |  | `comparison`: more better → better | Better is already comparative: don't add more. |
| GS-198 | My new laptop is better than the old one. |  | ✅ correta |  |
| GS-199 | He is more tall than me. |  | `comparison`: more tall → taller | One-syllable adjectives take -er: tall → taller. |
| GS-200 | He is taller than me. |  | ✅ correta | Nota: 'Than me' is normal in speech; 'than I am' is also correct. |
| GS-281 | This is the more important feature. | There are ten features in this release. | `comparison`: the more important → the most important | For the top of a group of three or more, use the superlative: the most important. |
| GS-282 | This is the most important feature. | There are ten features in this release. | ✅ correta |  |

## false_friends

_False cognates (Portuguese meaning in mind)_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-201 | Actually, I work as a backend developer. | PT: Atualmente, trabalho como desenvolvedor backend. | `false_friend`: Actually → Currently / Right now / These days / Nowadays / At the moment / Now | Actually = na verdade. Atualmente = currently / right now / these days. |
| GS-202 | Currently, I work as a backend developer. | PT: Atualmente, trabalho como desenvolvedor backend. | ✅ correta |  |
| GS-203 | Actually, I'm a backend developer, not a designer. | PT: Na verdade, sou desenvolvedor backend, não designer. | ✅ correta | Nota: Actually = na verdade: correct here. |
| GS-204 | I pretend to move abroad next year. | PT: Pretendo me mudar para o exterior no ano que vem. | `false_friend`: I pretend → I intend / I plan / I'm planning | Pretend = fingir. Pretender = intend / plan. |
| GS-205 | I plan to move abroad next year. | PT: Pretendo me mudar para o exterior no ano que vem. | ✅ correta |  |
| GS-206 | I assisted a great talk yesterday. | PT: Assisti a uma palestra ótima ontem. | `false_friend`: assisted → attended / watched / saw / went to | Assist = ajudar. Assistir a uma palestra = attend (or watch) a talk. |
| GS-207 | I attended a great talk yesterday. | PT: Assisti a uma palestra ótima ontem. | ✅ correta |  |
| GS-208 | I'm going to the library to buy a book. | PT: Vou à livraria comprar um livro. | `false_friend`: library → bookstore / bookshop | Library = biblioteca. Livraria = bookstore (US) / bookshop (UK). |
| GS-209 | I'm going to the bookstore to buy a book. | PT: Vou à livraria comprar um livro. | ✅ correta |  |
| GS-210 | All my parents came to the wedding. | PT: Todos os meus parentes vieram ao casamento. | `false_friend`: parents → relatives / family | Parents = pais (mãe e pai). Parentes = relatives. |
| GS-211 | All my relatives came to the wedding. | PT: Todos os meus parentes vieram ao casamento. | ✅ correta |  |
| GS-212 | Push the door to open it. | PT: Puxe a porta para abrir. | `false_friend`: Push → Pull | Push = empurrar. Puxar = pull. |
| GS-213 | Pull the door to open it. | PT: Puxe a porta para abrir. | ✅ correta |  |
| GS-214 | I have a doubt about the API. | You want to ask something about how the API works. · PT: Tenho uma dúvida sobre a API. | `false_friend`: doubt → question | In American and British English, a doubt is uncertainty or distrust. Dúvida (pergunta) = question.<br>Nota: In Indian English, 'doubt' meaning 'question' is common.<br>Fontes: [1](https://en.wiktionary.org/wiki/doubt) |
| GS-215 | I have a question about the API. | You want to ask something about how the API works. · PT: Tenho uma dúvida sobre a API. | ✅ correta |  |
| GS-287 | Eventually I work from home. | PT: Eventualmente trabalho de casa. | `false_friend`: Eventually → Occasionally / Sometimes / From time to time | Eventually = no fim, finalmente. Eventualmente = occasionally / sometimes. |
| GS-288 | Sometimes I work from home. | PT: Eventualmente trabalho de casa. | ✅ correta |  |
| GS-289 | I have a compromise tomorrow morning. | PT: Tenho um compromisso amanhã de manhã. | `false_friend`: a compromise → an appointment / a commitment / plans | A compromise = um acordo com concessões. Compromisso (na agenda) = appointment / commitment / plans. |
| GS-290 | I have an appointment tomorrow morning. | PT: Tenho um compromisso amanhã de manhã. | ✅ correta |  |
| GS-291 | I can't support this noise. | PT: Não suporto esse barulho. | `false_friend`: support → stand / bear / take | Support = apoiar. Suportar (tolerar) = stand / bear / put up with. |
| GS-292 | I can't stand this noise. | PT: Não suporto esse barulho. | ✅ correta |  |

## word_choice

_Collocations and word choice_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-216 | Can I make a question? |  | `word_choice`: make a question → ask a question | Ask a question, not make a question. |
| GS-217 | Can I ask a question? |  | ✅ correta |  |
| GS-218 | I did a mistake in the query. |  | `word_choice`: did a mistake → made a mistake | Make a mistake, not do a mistake. |
| GS-219 | I made a mistake in the query. |  | ✅ correta |  |
| GS-220 | She said me that the build failed. |  | `word_choice`: said me → told me / said to me | Tell someone something; say something (to someone): she told me that... |
| GS-221 | She told me that the build failed. |  | ✅ correta |  |
| GS-222 | I lost the bus this morning. | PT: Perdi o ônibus hoje de manhã. | `word_choice`: lost → missed | Miss a bus, train or flight (lose = no longer have something). |
| GS-223 | I missed the bus this morning. | PT: Perdi o ônibus hoje de manhã. | ✅ correta |  |
| GS-224 | I'm boring with this task. |  | `word_choice`: boring → bored | -ed adjectives describe how you feel (bored); -ing adjectives describe the thing (the task is boring). |
| GS-225 | I'm bored with this task. |  | ✅ correta |  |
| GS-226 | I'm very interesting in machine learning. |  | `word_choice`: interesting → interested | Interested = how you feel; interesting = what causes the feeling. |
| GS-227 | I'm very interested in machine learning. |  | ✅ correta |  |
| GS-228 | I stayed sick last week. | PT: Fiquei doente semana passada. | `word_choice`: stayed → was / got / fell | Ficar doente = be/get sick (stay = permanecer). |
| GS-229 | I was sick last week. | PT: Fiquei doente semana passada. | ✅ correta |  |
| GS-230 | Can you borrow me your charger? |  | `word_choice`: borrow me → lend me | Lend = give for a time (lend me); borrow = take for a time (Can I borrow your charger?).<br>Nota: 'Borrow me' meaning 'lend me' is regional (US Upper Midwest) and nonstandard elsewhere.<br>Fontes: [1](https://www.merriam-webster.com/dictionary/borrow) |
| GS-231 | Can you lend me your charger? |  | ✅ correta |  |
| GS-232 | I need to win more money. | You are talking about your salary. · PT: Preciso ganhar mais dinheiro. | `word_choice`: win → earn / make | Earn or make money from work; win a prize or a game. |
| GS-233 | I need to earn more money. | You are talking about your salary. · PT: Preciso ganhar mais dinheiro. | ✅ correta |  |
| GS-267 | I'm yet working on it. | PT: Ainda estou trabalhando nisso. | `word_choice`: yet → still | Still = ainda (something continues). Yet is for negatives and questions: I haven't finished yet. |
| GS-268 | I'm still working on it. | PT: Ainda estou trabalhando nisso. | ✅ correta |  |
| GS-269 | I don't work there more. | PT: Não trabalho mais lá. | `word_choice`: more → anymore / any more | Não... mais (no longer) = not... anymore: I don't work there anymore. |
| GS-270 | I don't work there anymore. | PT: Não trabalho mais lá. | ✅ correta |  |
| GS-273 | I knew my wife at a party. | PT: Conheci minha esposa numa festa. | `word_choice`: knew → met | Conhecer alguém pela primeira vez = meet. Know = already be familiar with someone. |
| GS-274 | I met my wife at a party. | PT: Conheci minha esposa numa festa. | ✅ correta |  |
| GS-275 | The party was funny. | PT: A festa foi divertida. | `word_choice`: funny → fun | Fun = divertido (enjoyable). Funny = engraçado (it makes you laugh). |
| GS-276 | The party was fun. | PT: A festa foi divertida. | ✅ correta |  |
| GS-283 | I'm doing home office today. | PT: Estou de home office hoje. | `word_choice`: doing home office → working from home / working remotely | A home office is a room. To work remotely = work from home: I'm working from home today. |
| GS-284 | I'm working from home today. | PT: Estou de home office hoje. | ✅ correta |  |
| GS-285 | Let's mark a meeting for Friday. | PT: Vamos marcar uma reunião para sexta. | `word_choice`: mark → schedule / set up / book / arrange | Marcar uma reunião = schedule / set up / book a meeting. |
| GS-286 | Let's schedule a meeting for Friday. | PT: Vamos marcar uma reunião para sexta. | ✅ correta |  |

## negation

_Negatives and agreement with negatives_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-234 | Me too don't like it. |  | `negation`: Me too don't like it → I don't like it either / Me neither / Neither do I | To agree with a negative: Me neither / Neither do I / I don't like it either. |
| GS-235 | I don't like it either. |  | ✅ correta |  |
| GS-236 | I don't know nothing about it. |  | `negation`: nothing → anything | Standard English uses only one negative: I don't know anything / I know nothing. |
| GS-237 | I don't know anything about it. |  | ✅ correta |  |

## natural_speech

_Correct informal speech that models tend to over-correct_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-238 | I'm good, thanks. |  | ✅ correta | Nota: Very common and correct in speech.<br>Fontes: [1](https://grammarist.com/usage/good-or-well/) |
| GS-239 | There's a lot of work to do. |  | ✅ correta | Nota: Work is uncountable, so there's is correct. |
| GS-240 | Can I get a coffee, please? | Variedade: US | ✅ correta | Nota: Standard in American English. Some British speakers dislike it, but it is not an error.<br>Fontes: [1](https://cmosshoptalk.com/2013/07/01/this-month-were-talking-about-american-english-versus-british-english-with-linguist-lynne-murphy/) |
| GS-241 | Neither of us has time today. |  | ✅ correta | Nota: 'Neither of us have' is also common in speech.<br>Fontes: [1](https://dictionary.cambridge.org/grammar/british-grammar/neither-neither-nor-and-not-either_2) |
| GS-242 | Whose laptop is this? |  | ✅ correta |  |
| GS-243 | I'd rather work from home. |  | ✅ correta |  |
| GS-244 | What do you do for a living? |  | ✅ correta |  |
| GS-245 | We should've tested it before the release. |  | ✅ correta |  |

## advanced_structures

_Conditionals, wish, passive, used to_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-246 | If I would have more time, I would learn Rust. | Avançado | `verb_tense`: would have → had | Second conditional: if + past simple, would + verb: If I had more time, I would learn Rust. |
| GS-247 | If I had more time, I would learn Rust. | Avançado | ✅ correta |  |
| GS-248 | If I would have known, I would have told you. | Avançado · ⚖️ Disputado (fora da pontuação) | `verb_tense`: would have known → had known | Third conditional: if + past perfect, would have + past participle: If I had known, I would have told you.<br>Nota: Sources disagree: 'If I would have known' is widespread in casual American speech but usage guides treat it as nonstandard. 'If I had known' is the safe standard.<br>Fontes: [1](https://languagelog.ldc.upenn.edu/nll/?p=24173), [2](https://journalpub.escholarship.org/ial/article/6886/galley/3985/download) |
| GS-249 | If I had known, I would have told you. | Avançado | ✅ correta |  |
| GS-250 | I wish I have more time. | Avançado | `verb_tense`: have → had | Wish about the present uses the past: I wish I had more time. |
| GS-251 | I wish I had more time. | Avançado | ✅ correta |  |
| GS-252 | The report was write by Ana. | Avançado | `verb_form`: write → written | The passive uses be + past participle: was written. |
| GS-253 | The report was written by Ana. | Avançado | ✅ correta |  |
| GS-254 | I used to working at night. | In the past you worked at night; now you don't. · Avançado | `verb_form`: used to working → used to work | Used to + base verb describes a past habit: I used to work at night. |
| GS-255 | I used to work at night. | In the past you worked at night; now you don't. · Avançado | ✅ correta |  |
| GS-256 | If I were you, I'd talk to the manager. | Avançado | ✅ correta |  |

## questions

_Asking questions: inversion, do-support, subject vs object questions, indirect and tag questions_

| ID | Frase | Contexto | Erro → correção | Regra / nota |
|---|---|---|---|---|
| GS-263 | How do you call this in English? |  | `word_choice`: How → What | Ask for a name with what: What do you call this in English? (Or: How do you say this in English?) |
| GS-264 | What do you call this in English? |  | ✅ correta |  |
| GS-265 | How is your name? |  | `word_choice`: How → What | Ask for someone's name with what: What's your name? (How are you? asks how someone feels.) |
| GS-266 | What's your name? |  | ✅ correta |  |
| GS-279 | Why you are late? |  | `word_order`: you are → are you | In questions, be goes before the subject: Why are you late? |
| GS-280 | Why are you late? |  | ✅ correta |  |
| GS-293 | Who you called yesterday? |  | `auxiliary`: Who you called → Who did you call | When who is the object, use did + subject + base verb: Who did you call? |
| GS-294 | Who did you call yesterday? |  | ✅ correta |  |
| GS-295 | Who did call you yesterday? | Someone called you yesterday and your friend wants to know who it was. | `auxiliary`: did call → called | When who is the subject, don't use do/did: Who called you?<br>Nota: Only possible with heavy emphasis on did, which is rare. |
| GS-296 | Who called you yesterday? | Someone called you yesterday and your friend wants to know who it was. | ✅ correta |  |
| GS-297 | Do you can help me? |  | `auxiliary`: Do you can → Can you | Modals (can, should, will) make questions on their own, without do: Can you help me? |
| GS-298 | Can you help me? |  | ✅ correta |  |
| GS-299 | How much time you need? |  | `auxiliary`: you need → do you need | Present simple questions with ordinary verbs need do/does: How much time do you need? |
| GS-300 | How much time do you need? |  | ✅ correta |  |
| GS-301 | What does mean deploy? |  | `word_order`: does mean deploy → does deploy mean | Question order: What does + subject + mean? What does deploy mean? |
| GS-302 | What does deploy mean? |  | ✅ correta |  |
| GS-303 | Why you didn't call me? |  | `word_order`: you didn't → didn't you | In negative questions, the auxiliary + n't goes before the subject: Why didn't you call me? |
| GS-304 | Why didn't you call me? |  | ✅ correta |  |
| GS-305 | Do you know what time does the meeting start? |  | `word_order`: what time does the meeting start → what time the meeting starts | Indirect questions use statement order, without do/does: Do you know what time the meeting starts? |
| GS-306 | Do you know what time the meeting starts? |  | ✅ correta |  |
| GS-307 | You're the new developer, isn't it? |  | `auxiliary`: isn't it → aren't you | Tag questions repeat the auxiliary and the subject of the sentence: You're new, aren't you?<br>Nota: Invariant 'isn't it?' is common in Indian English but nonstandard in US and UK English. |
| GS-308 | You're the new developer, aren't you? |  | ✅ correta |  |
| GS-309 | How do you say saudade in English? |  | ✅ correta | Nota: Correct: How do you say X? / What do you call X? |
| GS-310 | Is there anything else you'd like to know? |  | ✅ correta |  |
| GS-311 | What would a typical day in this role look like? | Avançado | ✅ correta | Nota: A good question to ask at the end of a job interview. |
| GS-312 | What is the next steps? |  | `agreement`: is → are | Steps is plural: What are the next steps? |
| GS-313 | What are the next steps? |  | ✅ correta |  |
