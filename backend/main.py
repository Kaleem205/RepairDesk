import json
import logging
import shutil
import subprocess
import wave
from math import isfinite
from pathlib import Path
from tempfile import TemporaryDirectory
from time import perf_counter

from fastapi import FastAPI, HTTPException, UploadFile

from backend.noise import load_and_reduce_noise
from backend.speech import detect_speech
from backend.storage import get_analysis, save_analysis
from backend.transcription import transcribe_audio_with_timestamps

app = FastAPI(title="RepairDesk API")
logger = logging.getLogger(__name__)

AUDIO_CONTAINERS = {
    ".mp3": "mp3",
    ".wav": "wav",
    ".m4a": "m4a",
    ".ogg": "ogg",
    ".opus": "ogg",
}


@app.post("/recordings/inspect")
def inspect_recording(file: UploadFile):
    filename = file.filename or ""
    extension = Path(filename).suffix.lower()

    if extension not in AUDIO_CONTAINERS:
        raise HTTPException(415, "Upload an MP3, WAV, M4A, OGG, or OPUS file.")

    started_at = perf_counter()

    with TemporaryDirectory() as folder:
        audio_path = Path(folder) / f"recording{extension}"
        prepared_path = Path(folder) / "prepared.wav"

        with audio_path.open("wb") as destination:
            shutil.copyfileobj(file.file, destination)

        try:
            result = subprocess.run(
                [
                    "ffprobe", "-v", "error", "-select_streams", "a:0",
                    "-show_entries",
                    "stream=codec_name,sample_rate,channels:format=format_name,duration",
                    "-of", "json", str(audio_path),
                ],
                capture_output=True,
                text=True,
                check=True,
                timeout=15,
            )

            metadata = json.loads(result.stdout)
            stream = metadata["streams"][0]
            audio_format = metadata["format"]
            duration = float(audio_format["duration"])
            sample_rate = int(stream["sample_rate"])
            channels = int(stream["channels"])

            formats = audio_format["format_name"].split(",")
            if AUDIO_CONTAINERS[extension] not in formats:
                raise ValueError("The file extension does not match the audio container")
            if extension == ".opus" and stream["codec_name"] != "opus":
                raise ValueError("The file does not contain Opus audio")
            if not isfinite(duration) or duration <= 0 or sample_rate <= 0 or channels <= 0:
                raise ValueError("Invalid audio metadata")

            subprocess.run(
                [
                    "ffmpeg", "-nostdin", "-v", "error",
                    "-i", str(audio_path),
                    "-map", "0:a:0",
                    "-ar", "16000", "-ac", "1",
                    "-c:a", "pcm_s16le", str(prepared_path),
                ],
                capture_output=True,
                check=True,
                timeout=30,
            )

            with wave.open(str(prepared_path), "rb") as prepared:
                prepared_rate = prepared.getframerate()
                prepared_channels = prepared.getnchannels()

            speech_segments = detect_speech(prepared_path)

        except (
            subprocess.SubprocessError,
            KeyError,
            IndexError,
            ValueError,
            wave.Error,
            EOFError,
        ) as error:
            raise HTTPException(
                422, "The recording could not be read or converted."
            ) from error

        if not speech_segments:
            raise HTTPException(422, "No speech was detected in this recording.")

        original, cleaned = load_and_reduce_noise(prepared_path)
        original_transcription = transcribe_audio_with_timestamps(original)
        cleaned_transcription = transcribe_audio_with_timestamps(cleaned)

        has_transcript_content = any(
            character.isalnum()
            for transcription in (original_transcription, cleaned_transcription)
            for character in transcription["text"]
        )
        if not has_transcript_content:
            raise HTTPException(422, "No intelligible speech was found in this recording.")

        processing_seconds = perf_counter() - started_at
        real_time_factor = processing_seconds / duration

        return save_analysis({
            "filename": filename,
            "duration_seconds": round(duration, 3),
            "sample_rate_hz": sample_rate,
            "channels": channels,
            "prepared_audio": {
                "sample_rate_hz": prepared_rate,
                "channels": prepared_channels,
            },
            "speech_segments": speech_segments,
            "transcripts": {
                "original": original_transcription["text"],
                "noise_reduced": cleaned_transcription["text"],
            },
            "transcription_language": original_transcription["language"],
            "transcript_segments": {
                "original": original_transcription["segments"],
                "noise_reduced": cleaned_transcription["segments"],
            },
            "processing_seconds": round(processing_seconds, 3),
            "real_time_factor": round(real_time_factor, 3),
        })


@app.get("/recordings/{analysis_id}")
def retrieve_recording(analysis_id: str):
    result = get_analysis(analysis_id)

    if result is None:
        raise HTTPException(404, "No saved analysis has that ID.")

    return result


@app.post("/recordings/batch")
def inspect_batch(files: list[UploadFile]):
    results = []

    for file in files:
        item = {"filename": file.filename}

        try:
            analysis = inspect_recording(file)
        except HTTPException as error:
            item.update(
                status="failed",
                status_code=error.status_code,
                error=error.detail,
            )
        except Exception:
            logger.exception("Batch analysis failed")
            item.update(
                status="failed",
                status_code=500,
                error="The recording could not be processed.",
            )
        else:
            item.update(status="success", analysis=analysis)

        results.append(item)

    succeeded = sum(item["status"] == "success" for item in results)

    return {
        "total": len(results),
        "succeeded": succeeded,
        "failed": len(results) - succeeded,
        "results": results,
    }