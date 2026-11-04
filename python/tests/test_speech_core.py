"""O núcleo da transcrição (fluency.speech): o STREAMINFO, a decodificação, a regra das palavras, o motor roteirizado,
transcribe() e o speech_code_sha256. Só áudio sintético."""

import hashlib
import io
import shutil
import threading
import traceback

import numpy
import pytest
import soundfile

import flac_writer as fw
from fluency.speech import NOT_SPEECH_CODE, SPEECH_DIR, speech_code_digest
from fluency.speech.engines import ROLES, describe, load
from fluency.speech.engines.scripted import TIME_STEP_MS, timed
from fluency.speech.streaminfo import InvalidAudio, StreamInfo, check_format, read_streaminfo
from fluency.speech.transcribe import AudioTooLong, Transcription, TranscriptionFailed, read_audio, transcribe
from fluency.speech.words import Word, WordRuleError, check_words, fit_words, text_of
from speech_support import SENTINEL, FailingEngine, SlowEngine, WordsEngine, fixture

SCRIPT = {"display": "She works at home.", "proof": "She work at home."}


def reason(call, *args):
    with pytest.raises(InvalidAudio) as error:
        call(*args)
    return error.value.reason


# STREAMINFO


def test_le_o_streaminfo():
    info = read_streaminfo(fixture("sine-440hz-500ms.flac"))
    samples = fw.sine(500)
    assert info == StreamInfo(16000, 1, 16, 8000, hashlib.md5(fw.pcm_bytes([samples], 16)).digest())
    assert info.duration_ms == 500


@pytest.mark.parametrize("name, sample_rate, channels, bits", [
    ("silence-500ms-44100hz.flac", 44100, 1, 16), ("silence-500ms-stereo.flac", 16000, 2, 16),
    ("silence-500ms-24bit.flac", 16000, 1, 24),
])
def test_le_os_campos_do_formato(name, sample_rate, channels, bits):
    info = read_streaminfo(fixture(name))
    assert (info.sample_rate, info.channels, info.bits_per_sample) == (sample_rate, channels, bits)


def test_duracao_arredonda_para_baixo():
    assert read_streaminfo(fw.encode([[0] * 16015])).duration_ms == 1000
    assert read_streaminfo(fw.encode([[0] * 16016])).duration_ms == 1001


def _streaminfo_block(total=16000):
    return fw.streaminfo(16000, 1, 16, total, bytes(16))


@pytest.mark.parametrize("data", [
    b"", b"fLa", b"fLaC", b"RIFF$\x00\x00\x00WAVEfmt ", b"ID3\x04" + bytes(40), b"OggS" + bytes(40),
    b"fLaC" + bytes([0x80]) + (34).to_bytes(3, "big") + bytes(20),                       # STREAMINFO cortado
    b"fLaC" + bytes([0x80]) + (33).to_bytes(3, "big") + bytes(33),                       # tamanho errado
    b"fLaC" + bytes([0x84]) + (8).to_bytes(3, "big") + bytes(8),                         # primeiro bloco não é STREAMINFO
    b"fLaC" + bytes([0x00]) + (34).to_bytes(3, "big") + _streaminfo_block(),             # sem o último bloco
    b"fLaC" + bytes([0x00]) + (34).to_bytes(3, "big") + _streaminfo_block()
    + bytes([0x80]) + (34).to_bytes(3, "big") + _streaminfo_block(),                     # dois STREAMINFO
    b"fLaC" + bytes([0x00]) + (34).to_bytes(3, "big") + _streaminfo_block()
    + bytes([0xFF]) + (0).to_bytes(3, "big"),                                            # bloco do tipo 127
])
def test_o_que_nao_e_flac(data):
    assert reason(read_streaminfo, data) == "not_flac"


@pytest.mark.parametrize("name, expected", [
    ("silence-500ms-44100hz.flac", ("sample_rate", 16000, 44100)),
    ("silence-500ms-stereo.flac", ("channels", 1, 2)),
    ("silence-500ms-24bit.flac", ("bits_per_sample", 16, 24)),
    ("silence-1500ms-no-length.flac", ("unknown_length", None, None)),
])
def test_formato_fora_do_contrato(name, expected):
    with pytest.raises(InvalidAudio) as error:
        check_format(read_streaminfo(fixture(name)))
    assert (error.value.reason, error.value.expected, error.value.found) == expected


def test_8_bits_e_outras_taxas_tambem_sao_recusados():
    assert reason(lambda: check_format(read_streaminfo(fw.encode([[0] * 800], bits=8)))) == "bits_per_sample"
    assert reason(lambda: check_format(read_streaminfo(fw.encode([[0] * 800], sample_rate=48000)))) == "sample_rate"


# Decodificação


def test_decodifica_as_amostras_exatas():
    samples = fw.sine(500)
    audio = read_audio(fixture("sine-440hz-500ms.flac"), 60000)
    pcm = fw.pcm_bytes([samples], 16)
    assert audio.samples == pcm
    assert audio.samples_sha256 == hashlib.sha256(pcm).hexdigest()
    assert (audio.sample_rate, audio.duration_ms) == (16000, 500)


def test_flac_comprimido_de_outro_codificador():
    """Um FLAC com predição e Rice, da libFLAC, como sairá de um codificador de verdade: as mesmas amostras."""
    samples = fw.sine(700, frequency=330)
    buffer = io.BytesIO()
    soundfile.write(buffer, numpy.array(samples, dtype="int16"), 16000, format="FLAC", subtype="PCM_16")
    data = buffer.getvalue()
    assert len(data) < len(fw.encode([samples]))   # comprimiu de verdade
    audio = read_audio(data, 60000)
    assert audio.samples == fw.pcm_bytes([samples], 16)
    assert audio.samples_sha256 == read_audio(fw.encode([samples]), 60000).samples_sha256   # não depende da compressão


def test_md5_ausente_e_aceito():
    assert read_audio(fw.encode([fw.sine(500)], md5=b""), 60000).duration_ms == 500


def test_md5_que_nao_confere():
    assert reason(read_audio, fixture("silence-1500ms-bad-md5.flac"), 60000) == "md5_mismatch"


def test_truncado_e_corrompido():
    assert reason(read_audio, fixture("silence-1500ms-truncated.flac"), 60000) == "corrupt"
    assert reason(read_audio, fw.encode([fw.sine(500)])[:-2000], 60000) == "corrupt"


@pytest.mark.parametrize("md5", [None, b""])
def test_quadro_com_crc_errado_e_recusado_mesmo_sem_md5(md5):
    data = bytearray(fw.encode([fw.sine(500)], md5=md5))
    data[len(data) // 2] ^= 0xFF
    assert reason(read_audio, bytes(data), 60000) == "corrupt"


def test_streaminfo_com_mais_amostras_que_o_arquivo():
    assert reason(read_audio, fw.encode([fw.sine(500)], total=9000, md5=b""), 60000) == "corrupt"


def test_metadados_a_mais_nao_atrapalham():
    data = fw.encode([fw.sine(500)], comments=["TITLE=teste"], padding=1000)
    assert read_audio(data, 60000).samples == fw.pcm_bytes([fw.sine(500)], 16)


def test_longo_demais_e_recusado_antes_de_decodificar(monkeypatch):
    def never(*_):
        raise AssertionError("decodificou")

    monkeypatch.setattr("fluency.speech.transcribe.decode", never)
    with pytest.raises(AudioTooLong) as error:
        read_audio(fixture("silence-60001ms.flac"), 60000)
    assert (error.value.duration_ms, error.value.max_duration_ms) == (60001, 60000)


def test_no_limite_passa():
    assert read_audio(fixture("silence-60000ms.flac"), 60000).duration_ms == 60000
    with pytest.raises(AudioTooLong):
        read_audio(fixture("silence-60000ms.flac"), 59999)


def test_repr_nao_mostra_o_audio_nem_a_fala():
    audio = read_audio(fixture("sine-440hz-500ms.flac"), 60000)
    assert "samples=" not in repr(audio) and len(repr(audio)) < 200
    transcription = Transcription("m", (Word(SENTINEL, 0, 1),), 10)
    assert SENTINEL not in repr(transcription) and SENTINEL not in repr(Word(SENTINEL, 0, 1))


# A regra das palavras


def test_texto_e_as_palavras_juntadas_por_um_espaco():
    assert text_of([Word("I", 0, 10), Word("need", 10, 20), Word("sleep.", 30, 40)]) == "I need sleep."
    assert text_of([]) == ""


def test_corta_o_fim_da_ultima_na_duracao():
    words = fit_words([Word("I", 0, 400), Word("am.", 400, 560)], 500)
    assert words == [Word("I", 0, 400), Word("am.", 400, 500)]


def test_dentro_da_regra_fica_como_esta():
    words = [Word("I", 0, 0), Word("am", 0, 200), Word("here.", 300, 500)]
    assert fit_words(words, 500) == words
    assert fit_words([], 0) == []


@pytest.mark.parametrize("words, duration", [
    ([Word("I", -10, 100)], 500),                              # antes do começo
    ([Word("I", 200, 100)], 500),                              # fim antes do início
    ([Word("I", 0, 300), Word("am", 200, 400)], 500),          # sobreposição
    ([Word("I", 300, 400), Word("am", 100, 200)], 500),        # fora de ordem
    ([Word("I", 0, 600), Word("am", 600, 700)], 500),          # passa da duração antes da última
    ([Word("I", 0, 100), Word("am", 600, 700)], 500),          # a última começa depois do fim
    ([Word("", 0, 100)], 500),                                 # vazia
    ([Word("I am", 0, 100)], 500),                             # com espaço
    ([Word("I\tam", 0, 100)], 500),
    ([Word("I", 0.0, 100)], 500),                              # tempo que não é inteiro
    ([Word("I", 0, True)], 500),
    ([Word(None, 0, 100)], 500),
    ([("I", 0, 100)], 500),                                    # não é um Word
])
def test_fora_da_regra_e_erro(words, duration):
    with pytest.raises(WordRuleError):
        fit_words(words, duration)


def test_erro_da_regra_nao_mostra_a_palavra():
    with pytest.raises(WordRuleError) as error:
        check_words([Word(SENTINEL, 0, 300), Word(SENTINEL, 200, 400)], 500)
    assert SENTINEL not in str(error.value)


# O motor roteirizado


@pytest.mark.parametrize("duration", [0, 1, 9, 10, 333, 1500, 1503, 59999, 60000])
@pytest.mark.parametrize("count", [1, 2, 3, 7, 13, 40])
def test_tempos_do_roteiro_seguem_a_regra(duration, count):
    words = timed([f"w{i}" for i in range(count)], duration)
    check_words(words, duration)
    assert all(w.start_ms % TIME_STEP_MS == 0 and w.end_ms % TIME_STEP_MS == 0 for w in words)
    assert all(a.end_ms == b.start_ms for a, b in zip(words, words[1:]))   # sem pausas
    assert words[0].start_ms == 0 and words[-1].end_ms == duration // TIME_STEP_MS * TIME_STEP_MS


def test_roteiro_e_deterministico():
    engine = load("scripted")
    audio = read_audio(fixture("silence-1500ms.flac"), 60000)
    first = [transcribe(fixture("silence-1500ms.flac"), engine, max_duration_ms=60000, script=SCRIPT).as_dict() for _ in range(3)]
    for result in first:
        result.pop("timing_ms")
    assert first[0] == first[1] == first[2]
    assert [w.as_dict() for w in engine.transcribe("display", audio, {"display": " a  b ", "proof": ""})] == [
        {"word": "a", "start_ms": 0, "end_ms": 750}, {"word": "b", "start_ms": 750, "end_ms": 1500}]


def test_descricao_do_motor():
    identity = describe(load("scripted"))
    assert identity["origin"] == "fake"
    assert identity["models"] == {"display": {"model": "scripted-display", "time_step_ms": 10},
                                  "proof": {"model": "scripted-proof", "time_step_ms": 10}}
    assert len(identity["config_sha256"]) == 64 and identity["config_sha256"] == describe(load("scripted"))["config_sha256"]


# transcribe()


def test_transcribe_devolve_as_duas_e_os_tempos():
    result = transcribe(fixture("silence-1500ms.flac"), load("scripted"), max_duration_ms=60000, script=SCRIPT)
    body = result.as_dict()
    assert body["audio"]["duration_ms"] == 1500
    assert (body["display"]["text"], body["proof"]["text"]) == (SCRIPT["display"], SCRIPT["proof"])
    assert list(body["timing_ms"]) == ["decode", "queue", *ROLES, "total"]


def test_motor_que_falha_nao_leva_a_mensagem():
    with pytest.raises(TranscriptionFailed) as error:
        transcribe(fixture("silence-1500ms.flac"), FailingEngine(), max_duration_ms=60000, script=SCRIPT)
    assert (error.value.role, error.value.cause) == ("display", "RuntimeError")
    assert SENTINEL not in str(error.value)
    assert SENTINEL not in "".join(traceback.format_exception(error.value))


def test_palavras_fora_da_regra_viram_falha():
    engine = WordsEngine([Word("I", 0, 300), Word("am", 200, 400)])
    with pytest.raises(TranscriptionFailed) as error:
        transcribe(fixture("silence-1500ms.flac"), engine, max_duration_ms=60000, script=SCRIPT)
    assert error.value.cause == "WordRuleError"


def test_lock_segura_so_o_motor():
    """A espera pelo lock entra em queue, e a decodificação acontece antes dele."""
    lock = threading.Lock()
    engine = SlowEngine(0.01)
    lock.acquire()
    timer = threading.Timer(0.1, lock.release)
    timer.start()
    result = transcribe(fixture("silence-1500ms.flac"), engine, max_duration_ms=60000, script=SCRIPT, lock=lock)
    timer.join()
    assert result.timing_ms["queue"] >= 80
    assert result.timing_ms["total"] >= result.timing_ms["queue"] + result.timing_ms["display"]


# speech_code_sha256


def test_pasta_do_nucleo_so_tem_codigo_que_entra_no_hash():
    """O speech_code_sha256 lê os *.py de python/fluency/speech/ e das subpastas. Um arquivo de outro tipo (uma lista,
    um modelo) mudaria a transcrição sem mudar o hash."""
    outside = [p.relative_to(SPEECH_DIR).as_posix() for p in SPEECH_DIR.rglob("*")
               if p.is_file() and "__pycache__" not in p.relative_to(SPEECH_DIR).parts and p.suffix != ".py"]
    assert outside == [], f"fora do speech_code_sha256: {outside}"
    assert all((SPEECH_DIR / rel).is_file() for rel in NOT_SPEECH_CODE)


def test_hash_cobre_as_subpastas_e_deixa_o_motor_falso_de_fora(tmp_path):
    copy = tmp_path / "speech"
    shutil.copytree(SPEECH_DIR, copy, ignore=shutil.ignore_patterns("__pycache__"))
    assert speech_code_digest(copy) == speech_code_digest()
    (copy / "engines/scripted.py").unlink()   # como na imagem, sem o motor falso
    assert speech_code_digest(copy) == speech_code_digest()
    (copy / "engines/novo.py").write_text("x = 1\n")
    with_new = speech_code_digest(copy)
    assert with_new != speech_code_digest()
    with open(copy / "words.py", "a", encoding="utf-8") as f:
        f.write("\n# mudança\n")
    assert speech_code_digest(copy) != with_new


def test_camada_http_fica_fora_da_pasta_do_hash():
    service = (SPEECH_DIR.parent / "services/speech.py").resolve()
    assert service.is_file() and SPEECH_DIR not in service.parents
