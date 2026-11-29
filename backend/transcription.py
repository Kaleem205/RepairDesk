from functools import lru_cache

from faster_whisper import WhisperModel


@lru_cache(maxsize=1)
def get_model():
    return WhisperModel("base", device="cpu", compute_type="int8")


def transcribe_audio(samples):
    segments, _ = get_model().transcribe(
        samples,
        language="en",
        vad_filter=False,
    )
    return " ".join(segment.text.strip() for segment in segments)