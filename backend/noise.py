import noisereduce as nr
import numpy as np
from scipy.io.wavfile import read


def load_and_reduce_noise(audio_path):
    """Read a prepared 16-bit WAV and return both versions as audio samples."""
    sample_rate, samples = read(audio_path)

    # Scale the 16-bit samples to the range -1 to 1.
    original = samples.astype(np.float32) / 32768.0

    cleaned = nr.reduce_noise(
        y=original,
        sr=sample_rate,
        prop_decrease=0.75,
    )
    cleaned = np.clip(cleaned, -1, 1).astype(np.float32)

    return original, cleaned