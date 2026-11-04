"""A regra das palavras (data/contracts/speech/v1.json, "words").

- 0 ≤ start_ms ≤ end_ms ≤ duration_ms, em ms inteiros;
- em ordem e sem sobreposição: cada palavra começa depois do fim da anterior, ou nele;
- cada palavra é um texto sem espaço, e o texto da transcrição é sempre as palavras juntadas por um espaço.

Os tempos são brutos: o Elixir calcula as pausas e aplica os limites (docs/08, "Tempos brutos").
"""

import dataclasses


@dataclasses.dataclass(frozen=True)
class Word:
    word: str = dataclasses.field(repr=False)   # a fala fica fora do repr
    start_ms: int
    end_ms: int

    def as_dict(self):
        return {"word": self.word, "start_ms": self.start_ms, "end_ms": self.end_ms}


class WordRuleError(ValueError):
    """O motor devolveu palavras fora da regra. A mensagem diz só a posição e os tempos, nunca a palavra."""


def fit_words(words, duration_ms):
    """As palavras do motor dentro da regra. A única correção é cortar o fim da última na duração, porque o passo de
    tempo do modelo pode passar do fim do áudio. Qualquer outro desvio é erro do motor (WordRuleError)."""
    words = list(words)
    if words and isinstance(words[-1], Word) and type(words[-1].end_ms) is int and words[-1].end_ms > duration_ms:
        words[-1] = dataclasses.replace(words[-1], end_ms=duration_ms)
    check_words(words, duration_ms)
    return words


def check_words(words, duration_ms):
    """WordRuleError na primeira palavra fora da regra."""
    previous_end = 0
    for i, w in enumerate(words):
        if not isinstance(w, Word):
            raise WordRuleError(f"palavra {i}: não é um Word")
        if not isinstance(w.word, str) or not w.word or any(c.isspace() for c in w.word):
            raise WordRuleError(f"palavra {i}: vazia, com espaço ou fora de texto")
        if type(w.start_ms) is not int or type(w.end_ms) is not int:
            raise WordRuleError(f"palavra {i}: tempo que não é um inteiro")
        if not previous_end <= w.start_ms <= w.end_ms <= duration_ms:
            raise WordRuleError(f"palavra {i}: de {w.start_ms} a {w.end_ms} ms, depois de uma palavra que acaba em "
                                f"{previous_end} ms, num áudio de {duration_ms} ms")
        previous_end = w.end_ms


def text_of(words):
    return " ".join(w.word for w in words)
