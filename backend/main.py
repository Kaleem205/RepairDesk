import json
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

from fastapi import FastAPI, HTTPException, UploadFile

app = FastAPI(title="RepairDesk API")


@app.post("/recordings/inspect")
def inspect_recording(file: UploadFile):
    filename = file.filename or ""
    extension = Path(filename).suffix.lower()

    if extension not in {".mp3", ".wav"}:
        raise HTTPException(415, "Upload an MP3 or WAV file.")

    with TemporaryDirectory() as folder:
        audio_path = Path(folder) / f"recording{extension}"
        with audio_path.open("wb") as destination:
            shutil.copyfileobj(file.file, destination)

        try:
            result = subprocess.run(
                [
                    "ffprobe", "-v", "error", "-select_streams", "a:0",
                    "-show_entries",
                    "stream=sample_rate,channels:format=format_name,duration",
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

            if audio_format["format_name"] != extension[1:] or duration <= 0:
                raise ValueError("Invalid audio format or duration")

            return {
                "filename": filename,
                "duration_seconds": round(duration, 3),
                "sample_rate_hz": int(stream["sample_rate"]),
                "channels": int(stream["channels"]),
            }

        except (subprocess.SubprocessError, KeyError, IndexError, ValueError) as error:
            raise HTTPException(422, "The recording could not be read.") from error