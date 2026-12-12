---
layout: docs
title: Model and data licenses
description: The source code license does not change the separate terms for model weights, packages, or optional benchmark data.
permalink: /docs/model-and-data-licenses/
---

## Repository code

The `LICENSE` file applies to original source code and documentation in this repository. It does not sublicense model weights, Python packages, job advertisements, resumes, or benchmark datasets.

## Scoring models

The default scorer uses `perplexity/pplx-decider-v1.3:free` through [OpenRouter](https://openrouter.ai/perplexity/pplx-decider-v1.3%3Afree). Review OpenRouter's current model and platform terms before use; model availability and pricing can change.

## Optional datasets

- [Vanetik/Kogan vacancy-resume matching dataset](https://github.com/NataliaVanetik/vacancy-resume-matching-dataset): source repository declares GPL-3.0 and requests citation of the associated paper. It is downloaded separately, not bundled here. Review the repository's license and attribution requirements before use.
- [Kaggle Resume Dataset](https://www.kaggle.com/datasets/snehaanbhawal/resume-dataset): Kaggle metadata lists CC0. The examples originate from a public resume-example site and may still contain identifying information. Do not publish personal resume content merely because a dataset card lists a permissive license.
- [Role Radar dataset](https://huggingface.co/datasets/oksomu/role-radar-dataset): the current dataset card identifies Apache-2.0. Its profiles include synthetic content; review provenance, privacy terms, and its label-generation notes before using the data.
- ATS validation sources: download and review the current source license, privacy terms, and label provenance before use. These files are not bundled with the public repository.

## Before a public release

Keep downloaded files, normalized candidate text, reports, cache entries, and private input maps out of version control. Verify this locally with `git status --short` and `git check-ignore -v <path>`. A source citation is not a license grant; seek legal review if the rights or permitted use are unclear.
