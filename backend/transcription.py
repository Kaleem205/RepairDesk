from functools import lru_cache

from faster_whisper import WhisperModel


@lru_cache(maxsize=1)
def get_model():
    return WhisperModel("base", device="cpu", compute_type="int8")


def transcribe_audio(samples):
    return transcribe_audio_with_timestamps(samples)["text"]


def transcribe_audio_with_timestamps(samples):
    language = "en"
    segments, _ = get_model().transcribe(
        samples,
        language=language,
        vad_filter=False,
    )

    timed_segments = [
        {
            "start_seconds": round(segment.start, 3),
            "end_seconds": round(segment.end, 3),
            "text": segment.text.strip(),
        }
        for segment in segments
    ]

    return {
        "text": " ".join(segment["text"] for segment in timed_segments),
        "language": language,
        "segments": timed_segments,
    }