# Resume Grader

**A native Mac app for reviewing resumes against a job description.** Drop in a batch of PDFs, inspect the text before it leaves your Mac, and review a five-part score alongside your own notes. You decide which resumes to shortlist.

[**Download for Mac · Apple Silicon (ZIP, 39 MB)**](https://raw.githubusercontent.com/ranjeet-h/resume-grader/master/Resume-Grader-macOS-arm64.zip)

[Install](#mac-app) · [Build from source](#build-from-source) · [Screenshots](#screenshots) · [Use the CLI](#cli) · [Privacy](docs/privacy-and-safety.md)

![Resume Grader showing seven fictional resumes, a five-part score breakdown and a reviewer’s notes](docs/screenshots/review.png)

*All screenshots use fictional profiles, illustrative scores and example reviewer decisions. They show the interface and do not measure model accuracy.*

## How it works

- **Read locally.** PDFKit extracts embedded text. Apple Vision reads scanned pages. Switch between the original and the text prepared for grading and check for missed personal details.
- **Grade one at a time.** Each uncached resume goes to [Perplexity Decider v1.3 Free](https://openrouter.ai/perplexity/pplx-decider-v1.3:free) through OpenRouter in one request with the job description. The app saves completed scores and stops on a provider error.
- **Review the evidence.** The 0–100 score combines skills, experience, seniority, domain and must-have requirements. Search by filename or notes, filter by your review status, and export all results, the current view or your shortlist.

> [!IMPORTANT]
> This is an experimental rubric for human review. A score is not a probability of success. Do not use it to make employment decisions. Redaction can miss identifying details. Review the [privacy guide](docs/privacy-and-safety.md) before using any real data.

## Screenshots

Click any screenshot to view it at full size.

| Set up a role and drop in files | Review results while the queue runs |
| --- | --- |
| [![Job description and multi-file drop area](docs/screenshots/setup.png)](docs/screenshots/setup.png) | [![Three files graded, one processing and the rest waiting](docs/screenshots/queue.png)](docs/screenshots/queue.png) |

### Check what you send

The **Original** and **Grading text** tabs show the same fictional PDF. In this example the name, email and phone number are masked. Opening either preview makes no API call.

| Original PDF | Grading text |
| --- | --- |
| [![Synthetic PDF with example contact fields](docs/screenshots/original.png)](docs/screenshots/original.png) | [![Extracted text with redacted name, email and phone](docs/screenshots/grading-text.png)](docs/screenshots/grading-text.png) |

### Review filters, notes and shortlist

| Unreviewed | Shortlisted |
| --- | --- |
| [![Unreviewed files](docs/screenshots/unreviewed.png)](docs/screenshots/unreviewed.png) | [![Shortlist and reviewer notes](docs/screenshots/shortlist.png)](docs/screenshots/shortlist.png) |
| **On hold** | **Pass** |
| [![Files marked on hold](docs/screenshots/hold.png)](docs/screenshots/hold.png) | [![Files marked pass](docs/screenshots/pass.png)](docs/screenshots/pass.png) |

### Job editor and OpenRouter settings

| Edit the job | Manage the Keychain entry |
| --- | --- |
| [![Job title and requirements editor](docs/screenshots/job.png)](docs/screenshots/job.png) | [![OpenRouter settings with an empty secure input](docs/screenshots/settings.png)](docs/screenshots/settings.png) |

## Mac app

### Install the built app

[Download Resume Grader for Apple Silicon](https://raw.githubusercontent.com/ranjeet-h/resume-grader/master/Resume-Grader-macOS-arm64.zip) on a Mac with an M-series chip running macOS 14 or later. Unzip the archive and drag **Resume Grader.app** into Applications. The ZIP includes the Node runtime. **No API key is included.** Add [your own OpenRouter key](https://openrouter.ai/settings/keys) in Settings to grade resumes.

The app is ad-hoc signed and has not been notarized by Apple. macOS may block a downloaded copy. If you prefer, [build from source](#build-from-source).

Verify the [root ZIP](Resume-Grader-macOS-arm64.zip) with `shasum -a 256 Resume-Grader-macOS-arm64.zip`. The expected SHA-256 is `f4cfe64a057eff51701554de0b5fb6cf2f3e1858f7f877ea0f1ed9bf36be76b7`.

### Start a review

1. In **Settings**, paste an OpenRouter key and save it to macOS Keychain. You can replace or remove it here. The app does not read the CLI’s project key.
2. Enter a role and job description, then drop multiple PDF or UTF-8 TXT files into the window. **Preview → Grading text** shows the normalized resume text locally. Check scans and redaction before sending.
3. Choose **Grade this file** or **Grade all**. The latter covers every pending file in the workspace, including files hidden by search or filters. Each uncached resume uses one OpenRouter request with the role and job. Pause waits for the current request. After a rate limit, wait for the limit to reset and grade the remaining files manually.
4. Open the original document, review the five dimensions, record private notes and choose **Shortlist**, **On hold** or **Pass** yourself. Click the selected status again to clear it. Search filenames and notes or sort by score.
5. **Export CSV** saves all rows, the shortlist or the current view. Exports include private filenames and notes. **New review** clears this workspace after confirmation. Export first to keep a copy.

Only one review is saved at a time. Job edits reset scores and decisions. Keep the original documents in place so the app can reopen them.

The app uses PDFKit and Apple Vision OCR. Contact redaction can miss personal details. Review [privacy and safe use](docs/privacy-and-safety.md) before grading.

## Build from source

On macOS 14 or later with Xcode Command Line Tools, Node 22+ and pnpm 10, run these commands in the cloned repository.

```bash
pnpm install --frozen-lockfile
pnpm mac:build
open "dist/Resume Grader.app"
```

The development build uses your installed Node executable. Rebuild it if that path changes. Run `pnpm mac:test` for offline queue and export checks. On Apple Silicon, `pnpm mac:package` downloads and verifies a pinned Node runtime, builds the portable app and writes the ZIP at the repository root. Update the published checksum when replacing the ZIP.

## CLI

The CLI reads `OPENROUTER_API_KEY` from your environment or project `.env`. It does not access the app’s Keychain entry. The CLI reads embedded PDF text or TXT. Use the Mac app for scans.

Prepare a folder of `.pdf` or `.txt` resumes and a job JSON file, then validate inputs without loading the model:

```bash
pnpm exec tsx src/cli.ts match \
  --job ./examples/job.json \
  --resumes /absolute/path/to/resumes \
  --dry-run
```

Run the match after reviewing the dry-run summary:

```bash
pnpm exec tsx src/cli.ts match \
  --job ./examples/job.json \
  --resumes /absolute/path/to/resumes
```

The command evaluates all discovered resumes by default. Add `--limit 10 --seed 42` for a reproducible sample. See the [quick-start guide](docs/quickstart.md) for input rules, output files, network behavior, and benchmark commands.

## Historical benchmark (retired scorer)

These figures do not evaluate Decider.

The local run on the Vanetik/Kogan sample scored 30 resumes against five vacancies. Against mean human vacancy ranks, Laya reached 53.2% pairwise agreement; BM25 reached 58.2%. This dataset ranks vacancies for each resume, rather than candidates for one job, so it does not validate the intended candidate-ranking workflow. The observed results show no consistent Laya advantage over the baseline.

The [benchmark methodology](docs/benchmark-methodology.md) explains label provenance and the additional same-job evaluation needed before any quality claim. Scores are not match percentages.

## Local outputs

Run caches, benchmark source data, normalized candidate text, reports, rankings, and local filename maps are excluded by `.gitignore`. Still check `git status` before publishing: ignore rules are not a substitute for reviewing staged files. The resume-to-filename map is private and must not be shared.

## Checks

```bash
pnpm typecheck
pnpm lint
pnpm test
```

These checks do not send model requests, download model weights, or validate matching quality. The synthetic smoke command exercises actual inference and sends its fixture to the configured provider:

```bash
pnpm exec tsx src/cli.ts scoring:smoke --count 1
```

## Project docs

- [Documentation hub](docs/index.md)
- [Quick start and custom matching](docs/quickstart.md)
- [Privacy and safe use](docs/privacy-and-safety.md)
- [Benchmark methodology](docs/benchmark-methodology.md)
- [Provider architecture](docs/providers.md)
- [Model and data licenses](docs/model-and-data-licenses.md)
- [Implementation and historical results](IMPLEMENTATION.md)
- [Original PoC plan](laya-resume-matching-poc-implementation.md)

## License

Original repository code and documentation are under the MIT License. Model weights, dependencies, and optional datasets keep their own licenses; see [Model and data licenses](docs/model-and-data-licenses.md).
