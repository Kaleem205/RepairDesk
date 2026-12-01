import numpy as np
from faster_whisper.vad import VadOptions, get_speech_timestamps
from scipy.io.wavfile import read

SAMPLE_RATE = 16_000
VAD_OPTIONS = VadOptions(
    threshold=0.5,
    min_speech_duration_ms=200,
    min_silence_duration_ms=350,
    speech_pad_ms=100,
)


def detect_speech(audio_path):
    """Return Silero speech ranges in seconds for a prepared mono WAV."""
    sample_rate, samples = read(audio_path)
    if sample_rate != SAMPLE_RATE or samples.ndim != 1 or samples.dtype != np.int16:
        raise ValueError("Expected a 16 kHz mono 16-bit PCM WAV.")
    if samples.size == 0:
        return []

    audio = samples.astype(np.float32) / 32768.0
    ranges = get_speech_timestamps(
        audio,
        vad_options=VAD_OPTIONS,
        sampling_rate=sample_rate,
    )

    return [
        {
            "start_seconds": round(segment["start"] / sample_rate, 3),
            "end_seconds": round(segment["end"] / sample_rate, 3),
        }
        for segment in ranges
    ]