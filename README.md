# RepairDesk

RepairDesk is a Speech Processing course project for appliance repair teams. It turns a customer voice note or support recording into a reviewable transcript and an editable repair job. Staff can compare original and noise-reduced transcripts, review when speech occurred, assign a technician, and schedule a visit.

**Author** — Muhammad Kaleem · BS Data Science · Riphah International University

## Contents

- [What RepairDesk does](#what-repairdesk-does)
- [Architecture](#architecture)
- [Set up the backend on macOS](#set-up-the-backend-on-macos)
- [Run the iPhone app](#run-the-iphone-app)
- [API reference](#api-reference)
- [Verify the backend](#verify-the-backend)
- [Speech processing and evaluation](#speech-processing-and-evaluation)
- [Storage and privacy](#storage-and-privacy)
- [Troubleshooting](#troubleshooting)
- [Repository layout](#repository-layout)

## What RepairDesk does

| Screen | Workflow |
| --- | --- |
| **Analyze** | Import one MP3, WAV, M4A, OGG, or OPUS recording. Compare transcripts, review the speech timeline, and inspect technical details. |
| **Batch** | Submit several recordings together. Each file gets its own result or error, so a failed file does not interrupt processing of the others. |
| **Saved** | Reopen a server-side analysis by its ID or from the list of recently viewed results. |
| **Jobs** | Create a job manually or draft one from a transcript. Edit customer and appliance details, assign a technician, schedule a visit, open a service address in Apple Maps, and update the job status. **Today** shows visits scheduled for the current day. **Pending** groups overdue visits and jobs that need scheduling or assignment. |

The app opens in **Demo data** mode on a fresh install. Demo results use built-in examples. Select **Live backend** to analyze recordings with the Python service.

## Architecture

```mermaid
flowchart TD
    A["RepairDesk iPhone app"] -->|"Upload recording"| B["FastAPI on the Mac"]
    B --> C["Validate and convert to 16 kHz mono"]
    C --> D["Detect speech with Silero VAD"]
    D --> E["Transcribe original and noise-reduced audio"]
    E --> F["Save analysis JSON in SQLite"]
    F -->|"Return or retrieve result"| A
    A -->|"Save reviewed repair job"| G["On-device job storage"]
```

The backend handles validation, conversion, speech detection, transcription, and analysis storage. The iPhone app handles file selection, transcript review, and job management. Analyses can be retrieved by ID from the Mac. Repair jobs are stored on the iPhone.

## Set up the backend on macOS

### 1. Install the prerequisites

- **Git and Python.** The backend checks were run with Python **3.13.5** on Apple silicon.
- **FFmpeg and FFprobe.** Install both through Homebrew and confirm that Terminal can find them. [Homebrew FFmpeg formula](https://formulae.brew.sh/formula/ffmpeg)
- **Internet access** to install dependencies and download the Whisper model on the first uncached analysis. Transcription runs locally on the Mac.

```bash
git --version
python3 --version
brew install ffmpeg
ffmpeg -version
ffprobe -version
```

### 2. Clone the repository and install Python dependencies

If you already have the repository, open Terminal in that copy and start with `mkdir -p "$HOME/.venvs"`.

```bash
git clone https://github.com/Kaleem205/RepairDesk.git
cd RepairDesk

mkdir -p "$HOME/.venvs"
python3 -m venv "$HOME/.venvs/repairdesk"
source "$HOME/.venvs/repairdesk/bin/activate"
python -m pip install -r backend/requirements.txt
```

To use an installed version of Python, use its executable when creating the environment. For Python 3.13, run `python3.13 -m venv "$HOME/.venvs/repairdesk"`.

### 3. Start the server on the Mac

From the repository root, run the following commands and leave the Terminal window open.

```bash
source "$HOME/.venvs/repairdesk/bin/activate"
python -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
```

Open [RepairDesk API documentation](http://127.0.0.1:8000/docs) in Safari on the Mac. The **Verify the backend** section shows how to upload a recording and try a mixed batch.

### 4. Connect the iPhone in Live mode

1. Connect the Mac and iPhone to the same trusted network. Find the Mac's IPv4 address under **System Settings → Wi-Fi → Details → TCP/IP**.
2. In the Terminal running the server, press **Control+C**, then restart it with this command.

   ```bash
   python -m uvicorn backend.main:app --host 0.0.0.0 --port 8000
   ```

3. In Safari on the iPhone, open `http://MAC_LAN_IP:8000/docs`, replacing `MAC_LAN_IP` with the Mac's actual address. For a Mac at `192.168.1.10`, use `http://192.168.1.10:8000/docs`.
4. In RepairDesk, go to **Analyze** and tap the **Settings** gear. Select **Live backend**, enter the base address such as `http://192.168.1.10:8000`, and tap **Done**.

`0.0.0.0` is the server's bind address. Use the Mac's LAN address in the app. On a physical iPhone, `127.0.0.1` points to the iPhone itself.

## Run the iPhone app

### Build and install from Xcode

The repository targets **iOS 27.2**. Use **Xcode 27.2** or a later version that supports the project format and your device's iOS version. For Simulator, install a compatible iOS runtime in Xcode and select a simulated iPhone that meets the deployment target.

Open the project from the repository root.

```bash
open ios/RepairDesk/RepairDesk.xcodeproj
```

To run on a physical iPhone:

1. Connect and trust the iPhone, then select it as the run destination in Xcode.
2. Select the **RepairDesk** target and open **Signing & Capabilities**. Enable **Automatically manage signing** and select your development team. If Xcode reports a bundle identifier conflict, enter a unique identifier under your team. [Apple device setup and signing](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
3. If prompted, enable **Developer Mode** under **Settings → Privacy & Security** on the iPhone and confirm after restarting. [Apple Developer Mode instructions](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
4. Press **Command+R** in Xcode. If iOS asks for local network access, allow it for Live mode.

Keep personal signing settings local to your checkout.

### Try the main workflow

1. Save a permitted test recording in **Files**. In RepairDesk, open **Analyze → Choose Audio File**, pick the recording, and tap **Analyze Recording**.
2. Open **Compare** to review both transcripts. Use the speech timeline to see where the backend detected activity.
3. Tap **Create Repair Job**. Check the draft appliance name, issue, and suggested customer name against the recording before saving.
4. Add a service address, technician, and visit date as needed. Go to **Jobs → Today** for visits scheduled today, or open **Pending** to review jobs needing attention.
5. To reopen the underlying analysis, tap **Copy Analysis ID** on the result screen. In **Saved**, paste the ID and tap **Open Analysis**.

For a walkthrough without a server, select **Demo data**, then choose **Use a demo file** in **Analyze**.

## API reference

The local base URL is `http://127.0.0.1:8000` when starting the server on the Mac as shown above.

| Method and path | Input | Result |
| --- | --- | --- |
| `GET /docs` | None | Interactive API documentation. |
| `POST /recordings/inspect` | Multipart field `file` | One saved analysis with an ID, transcripts, speech activity, and timing metrics. |
| `POST /recordings/batch` | Repeated multipart field `files` | Returns `total`, `succeeded`, `failed`, and per-file `results`. A successful item includes `analysis`. A failed item includes `status_code` and `error`. |
| `GET /recordings/{analysis_id}` | Analysis ID in the URL | The stored analysis, or HTTP `404` if the ID cannot be found. |

### Analysis response

| Field | Meaning |
| --- | --- |
| `id`, `filename` | Unique analysis ID and submitted filename. |
| `duration_seconds`, `sample_rate_hz`, `channels` | Input recording metadata. |
| `prepared_audio` | Sample rate and channel count after conversion. |
| `speech_segments` | Speech activity ranges estimated by Silero VAD, each with `start_seconds` and `end_seconds`. |
| `transcripts` | Full transcript strings under `original` and `noise_reduced`. |
| `transcription_language` | Configured Whisper language, currently `en`. |
| `transcript_segments` | Whisper segments for both audio versions, with `start_seconds`, `end_seconds`, and `text`. |
| `processing_seconds`, `real_time_factor` | Server processing time for the analysis and its ratio to the recording duration. |

Silero VAD estimates when speech occurs. Whisper estimates timestamps for recognized phrases. The iPhone's speech activity timeline uses `speech_segments`. Analyses saved before the timestamp update may lack `transcription_language` and `transcript_segments`.

## Verify the backend

Run these commands in a **second Terminal window** from the repository root while the server is running. Save a short, permitted English recording as `data/sample.mp3` first. The `data/` directory is excluded from Git. If your recording is a WAV or M4A, use its actual filename in the commands.

### Upload one recording and retrieve the saved result

```bash
BASE_URL=http://127.0.0.1:8000
check_dir=$(mktemp -d)

curl -fsS -F "file=@data/sample.mp3" \
  "$BASE_URL/recordings/inspect" > "$check_dir/analysis.json"

python3 -m json.tool "$check_dir/analysis.json"

analysis_id=$(python3 -c 'import json, sys; print(json.load(sys.stdin)["id"])' \
  < "$check_dir/analysis.json")

curl -fsS "$BASE_URL/recordings/$analysis_id" | python3 -m json.tool
```

Expect both transcripts, speech activity ranges, timestamped transcript segments, and the same analysis ID in the retrieved result. You can also run the upload in Safari through **POST /recordings/inspect → Try it out → Choose File → Execute**. Read the **Server response** and **Response body** sections.

### Try a batch with mixed results

Use the same Terminal window so `BASE_URL` and `check_dir` are still set.

```bash
ffmpeg -hide_banner -loglevel error -n \
  -f lavfi -i anullsrc=r=16000:cl=mono -t 2 "$check_dir/silent.wav"

printf 'invalid audio\n' > "$check_dir/corrupt.mp3"
printf 'unsupported file type\n' > "$check_dir/unsupported.txt"

curl -fsS \
  -F "files=@data/sample.mp3" \
  -F "files=@$check_dir/silent.wav" \
  -F "files=@$check_dir/corrupt.mp3" \
  -F "files=@$check_dir/unsupported.txt" \
  "$BASE_URL/recordings/batch" | python3 -m json.tool
```

| Case | Expected result |
| --- | --- |
| Valid speech recording | Successful analysis with an ID. |
| Silent WAV | File-level `422` with a message indicating no speech was detected. |
| Corrupt MP3 | File-level `422` with a message indicating the file could not be read or converted. |
| Unsupported text file | File-level `415` with the supported formats. |
| Whole batch | HTTP `200` with four results, one success, and three failures. |
| Unknown analysis ID | HTTP `404` when requesting `GET /recordings/unknown-test-id`. |

For an additional check, run a batch with a noise-only recording and a normal voice note. Expect a no-speech error for the noise-only file and a successful analysis for the voice note.

## Speech processing and evaluation

### Signal processing and recognition

1. **Validate the upload.** FFprobe checks the first audio stream, container, duration, sample rate, and channel count.
2. **Standardize the signal.** FFmpeg prepares signed 16-bit PCM at 16 kHz, mono. The backend scales the PCM samples to floating point before speech detection and recognition.
3. **Estimate speech activity.** Silero VAD, provided by faster-whisper, estimates where speech occurs in the prepared audio. RepairDesk uses a speech probability threshold of 0.5, a minimum speech duration of 200 ms, a minimum silence duration of 350 ms, and 100 ms of padding around each detected range. If Silero finds no speech, the API returns HTTP 422 before starting transcription. [faster-whisper VAD documentation](https://github.com/SYSTRAN/faster-whisper#vad-filter)
4. **Compare two transcriptions.** The backend runs Whisper `base` through faster-whisper with CPU `int8` and English configured. It transcribes the prepared original signal and a noise-reduced copy produced by `noisereduce` with `prop_decrease=0.75`. Both passes use the full recording after the speech check. If both transcripts are empty or punctuation-only, the API returns HTTP 422. [faster-whisper](https://github.com/SYSTRAN/faster-whisper) · [noisereduce](https://github.com/timsainb/noisereduce)
5. **Save the result.** SQLite stores the analysis under a generated ID, including transcripts, both types of segments, and performance measurements.

### Reproduce the evaluation

- Use separate development, validation, and final test recordings. The course protocol calls for at least **3 development**, **5 validation**, and **10 final test** recordings. Final appliance-domain test results are pending.
- Listen to each test recording and verify the reference transcript independently. Keep references separate from model output and check customer names and appliance error codes by ear.
- Compare both transcript versions on the same clips using consistent text normalization. Calculate **word error rate (WER)** as `(substitutions + deletions + insertions) / reference words`. Sum errors and reference words across clips for the overall WER.
- Record `processing_seconds` and `real_time_factor` for each clip. Processing time covers both transcription passes and is measured before the SQLite write. It can include model loading on the first request. Warm up the model before collecting comparable timings.
- Report the batch success and failure counts, two examples of speech activity, and at least five observed transcription or pipeline errors. Record the machine, software versions, and model settings used for the run.

### Versions used for the backend checks

| Component | Version |
| --- | --- |
| Platform | macOS on Apple silicon |
| Python | 3.13.5 |
| FFmpeg | 9.0.2 |
| FastAPI / Uvicorn | 0.165.0 / 0.55.0 |
| faster-whisper / CTranslate2 | 1.2.1 / 4.8.4 |
| ONNX Runtime | 1.31.1 |
| NumPy / SciPy / noisereduce | 2.1.3 / 1.15.3 / 3.0.3 |
| python-multipart | 0.0.34 |

The install command uses the repository's dependency list. For an evaluation run, capture the exact installed environment with `python -m pip freeze`.

## Storage and privacy

- The backend saves analysis JSON in `data/repairdesk.sqlite3`. It processes uploads and converted audio in a temporary directory. Keep database backups private if they contain customer transcripts.
- The iPhone stores repair jobs in its local app container. Check customer names, phone numbers, addresses, and job details before sharing. Opening a service address in Maps sends that address to Apple Maps.
- Live mode is intended for development on a trusted local network. The backend has no authentication, and this setup uses HTTP. Use recordings you have permission to process and keep customer recordings, transcripts, and databases out of Git.
- Review transcripts and job drafts before making repair decisions. Silero can miss faint speech or misclassify some sounds. Noise reduction can help or hurt recognition depending on the clip. English is the configured recognition language.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| `ModuleNotFoundError` | Activate the virtual environment, run `python -m pip install -r backend/requirements.txt`, and start Uvicorn using the same Python. |
| FFmpeg or FFprobe command is missing | Run `ffmpeg -version` and `ffprobe -version` in the Terminal window used to start the backend. |
| The first analysis is slow or the model cannot download | Check the Mac's internet connection. Whisper may need to download its model files before it can run locally. |
| The iPhone cannot connect | Verify the Mac's current LAN IP, the app's saved URL, and local network permission. Both devices must be on the same network, and Uvicorn should be bound to `0.0.0.0` or the Mac's LAN IP. |
| The iPhone shows sample results | Select **Live backend** under **Analyze → Settings**. |
| Safari shows only `Example Value` | Run a request using **Try it out → Execute** and look for **Server response → Response body**. |
| The API reports `422` | Read the error message. Check that the recording plays, contains clear speech, and has an extension that matches its actual format. |
| The server says the port is already in use | Stop the previous Uvicorn process with **Control+C** in its Terminal, or select another port and update the URL in the app. |
| An older analysis lacks transcript timestamps | Upload the recording again to create a new analysis with the current response fields. |
| Xcode cannot install the app | Check signing, Developer Mode, the run destination, and the project's iOS deployment target. |

## Repository layout

| Path | Purpose |
| --- | --- |
| [`backend/main.py`](backend/main.py) | FastAPI endpoints, upload validation, conversion, and analysis pipeline. |
| [`backend/speech.py`](backend/speech.py) | Silero voice activity detection and speech time ranges. |
| [`backend/noise.py`](backend/noise.py) | Audio scaling and noise reduction. |
| [`backend/transcription.py`](backend/transcription.py) | Cached Whisper model and timestamped transcription. |
| [`backend/storage.py`](backend/storage.py) | SQLite storage and analysis retrieval. |
| [`backend/requirements.txt`](backend/requirements.txt) | Python dependencies. |
| [`ios/RepairDesk/RepairDesk.xcodeproj`](ios/RepairDesk/RepairDesk.xcodeproj) | Xcode project for the iPhone app. |
| [`ios/RepairDesk/RepairDesk/`](ios/RepairDesk/RepairDesk/) | SwiftUI screens, API client, and repair job models. |
| [`notebooks/01_audio_preparation.ipynb`](notebooks/01_audio_preparation.ipynb) | Audio preparation and early speech-detection experiments. |
| `data/` | Local recordings, evaluation outputs saved here, and the SQLite database. Excluded from Git. |