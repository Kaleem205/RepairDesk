import wave
from itertools import groupby
from struct import unpack


def detect_speech(audio_path):
    """Return the start and end times of likely speech in a prepared WAV."""
    with wave.open(str(audio_path), "rb") as audio:
        sample_rate = audio.getframerate()
        sample_count = audio.getnframes()
        samples = unpack(f"<{sample_count}h", audio.readframes(sample_count))

    frame_duration = 0.020  # 20 milliseconds
    samples_per_frame = int(sample_rate * frame_duration)

    energies = []
    for start in range(0, len(samples) - samples_per_frame + 1, samples_per_frame):
        frame = samples[start : start + samples_per_frame]
        energies.append(sum(sample ** 2 for sample in frame))

    threshold = 0.01 * max(energies, default=0)
    speech_flags = [energy > threshold for energy in energies]

    segments = []
    start_frame = 0

    for is_speech, group in groupby(speech_flags):
        end_frame = start_frame + len(list(group))

        if is_speech:
            segments.append({
                "start_seconds": round(start_frame * frame_duration, 3),
                "end_seconds": round(end_frame * frame_duration, 3),
            })

        start_frame = end_frame

    return segments