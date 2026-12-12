---
layout: docs
title: Scoring with OpenRouter
description: How Resume Grader sends a whole resume to Decider and reuses cached scores.
permalink: /docs/providers/
---

## One request per resume

The Mac app and CLI use [Perplexity Decider v1.3 Free](https://openrouter.ai/perplexity/pplx-decider-v1.3:free) through OpenRouter’s [Decisions API](https://openrouter.ai/docs/guides/features/decisions). Save the desktop key in Settings. For the CLI, set `OPENROUTER_API_KEY` in the project’s ignored `.env` file. Remove old provider and plugin settings before using the new version.

The Mac app reads PDFs with PDFKit and uses Apple Vision for pages with little or no embedded text. The CLI reads embedded text only. The scorer normalizes the text, attempts to redact contact fields and sends the entire resulting resume with the job description and five questions. The original PDF and filename stay on the Mac. Check scans carefully because OCR can miss content. A document that exceeds the service limit can fail.

## Scores and limits

Four scores use a 0–4 rubric. The total combines required skills (35%), relevant experience (30%), seniority (15%), domain (10%) and the estimated probability of meeting all must-haves (10%). Treat the result as an experimental rubric for review.

The cache key includes the requested model, rubric version, normalized job and redacted resume. A repeated match can reuse the saved answer even if the filename changes. A rate limit stops the batch without retry or fallback. Resume the remaining files manually after the limit resets.
