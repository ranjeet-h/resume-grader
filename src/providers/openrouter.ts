import type { AppConfig } from '../config.js';
import type { ScoringInput } from '../domain/types.js';
import { MATCHING_QUESTIONS, OPENROUTER_MODEL_ID } from '../scoring/rubric.js';
import { ModelResponseParseError } from './errors.js';
import {
  type CandidateEvaluator,
  type ModelEvaluationResponse,
  mapTypedAnswersToResult,
  prepareModelInput,
} from './evaluator.js';

const DECISIONS_URL = 'https://openrouter.ai/api/alpha/decisions';

export function createOpenRouterEvaluator(config: AppConfig): CandidateEvaluator {
  if (config.model !== OPENROUTER_MODEL_ID) {
    throw new Error(`OpenRouter built-in scoring requires ${OPENROUTER_MODEL_ID}`);
  }
  // The secret is deliberately read when a scoring evaluator is created, never as config state.
  const apiKey = process.env.OPENROUTER_API_KEY?.trim();
  if (!apiKey) throw new Error('OPENROUTER_API_KEY is required for the built-in OpenRouter scorer');

  return {
    async evaluate(input: ScoringInput) {
      const startedAt = Date.now();
      const normalized = prepareModelInput(input.job, input.candidate);
      const response = await fetch(DECISIONS_URL, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${apiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          model: config.model,
          state: {
            job: {
              title: normalized.job.title ?? '',
              description: normalized.job.description,
              seniority: normalized.job.seniority ?? '',
            },
            candidate: { resumeText: normalized.candidate.resumeText },
          },
          questions: MATCHING_QUESTIONS,
        }),
        signal: AbortSignal.timeout(60_000),
      });
      if (!response.ok) {
        throw Object.assign(
          new Error(`OpenRouter Decisions API returned HTTP ${response.status}`),
          { statusCode: response.status },
        );
      }
      let body: unknown;
      try {
        body = await response.json();
      } catch {
        throw new ModelResponseParseError('OpenRouter Decisions API returned invalid JSON');
      }
      const parsed = parseDecisionsResponse(body);
      const result = mapTypedAnswersToResult(
        { ...parsed, model: config.model },
        normalized,
        Date.now() - startedAt,
      );
      result.providerMetadata = {
        provider: 'openrouter',
        ...(parsed.model === config.model ? {} : { resolvedModel: parsed.model }),
        endpoint: DECISIONS_URL,
      };
      if (parsed.model !== config.model) {
        result.responseMetadata = {
          ...result.responseMetadata,
          modelId: parsed.model,
        };
      }
      return result;
    },
  };
}

function parseDecisionsResponse(value: unknown): ModelEvaluationResponse {
  const body = asRecord(value);
  const answers = asRecord(body?.['answers']);
  const usage = asRecord(body?.['usage']);
  const model = body?.['model'];
  const inputTokens = usage?.['input_tokens'];
  const outputTokens = usage?.['output_tokens'];
  const cost = usage?.['cost'];
  if (
    !answers ||
    typeof model !== 'string' ||
    !isAcceptedModelId(model) ||
    !Number.isInteger(inputTokens) ||
    (inputTokens as number) < 0 ||
    !Number.isInteger(outputTokens) ||
    (outputTokens as number) < 0 ||
    typeof cost !== 'number' ||
    !Number.isFinite(cost) ||
    cost < 0
  ) {
    throw new ModelResponseParseError(
      'OpenRouter Decisions response has an invalid model, answers, or usage',
    );
  }
  return {
    ...(typeof body?.['id'] === 'string' ? { id: body['id'] } : {}),
    model,
    answers,
    usage: {
      inputTokens: inputTokens as number,
      outputTokens: outputTokens as number,
      cost,
    },
  };
}

function isAcceptedModelId(model: string): boolean {
  return (
    model === OPENROUTER_MODEL_ID || /^perplexity\/pplx-decider-v1\.3-\d{8}(?::free)?$/.test(model)
  );
}

function asRecord(value: unknown): Record<string, unknown> | undefined {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return undefined;
  return value as Record<string, unknown>;
}
