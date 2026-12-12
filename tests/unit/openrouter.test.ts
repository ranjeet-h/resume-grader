import { afterEach, describe, expect, it, vi } from 'vitest';
import type { AppConfig } from '../../src/config.js';
import type { ScoringInput } from '../../src/domain/types.js';
import { createOpenRouterEvaluator } from '../../src/providers/openrouter.js';
import { MATCHING_QUESTIONS, OPENROUTER_MODEL_ID } from '../../src/scoring/rubric.js';

const config: AppConfig = {
  rootDir: '/tmp/resume-grader',
  rawDir: '/tmp/resume-grader/data/raw',
  normalizedDir: '/tmp/resume-grader/data/normalized',
  outputDir: '/tmp/resume-grader/output',
  cacheDir: '/tmp/resume-grader/cache/providers/openrouter',
  provider: 'openrouter',
  model: OPENROUTER_MODEL_ID,
};

const input: ScoringInput = {
  job: { id: 'job-1', title: 'Backend Engineer', description: 'TypeScript and PostgreSQL' },
  candidate: {
    id: 'candidate-1',
    source: 'custom',
    resumeText:
      'Jordan Example\njordan@example.com\nBuilt TypeScript backend services with PostgreSQL.',
  },
};

const apiResponse = {
  id: 'decision-1',
  model: 'perplexity/pplx-decider-v1.3-20261112',
  answers: {
    requiredSkills: { type: 'score', score: 4, probabilities: { '4': 0.9 }, confidence: 0.9 },
    relevantExperience: { type: 'score', score: 3, confidence: 0.8 },
    seniority: { type: 'score', score: 2, confidence: 0.7 },
    domainMatch: { type: 'score', score: 1, confidence: 0.6 },
    mustHaves: { type: 'noul', noul: 0.75 },
  },
  usage: { input_tokens: 321, output_tokens: 0, cost: 0 },
};

afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe('built-in OpenRouter Decisions evaluator', () => {
  it('requires the key only when the scoring evaluator starts', () => {
    vi.stubEnv('OPENROUTER_API_KEY', '');
    expect(() => createOpenRouterEvaluator(config)).toThrow('OPENROUTER_API_KEY is required');
  });

  it('sends normalized input as typed Decisions questions and maps the response', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    const fetchMock = vi.fn(
      async (_url: string | URL | Request, _init?: RequestInit) =>
        new Response(JSON.stringify(apiResponse), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        }),
    );
    vi.stubGlobal('fetch', fetchMock);

    const evaluator = createOpenRouterEvaluator(config);
    const result = await evaluator.evaluate(input);
    const [url, init] = fetchMock.mock.calls[0] as [string, RequestInit];
    const request = JSON.parse(String(init.body)) as {
      model: string;
      state: { candidate: { resumeText: string } };
      questions: typeof MATCHING_QUESTIONS;
    };

    expect(url).toBe('https://openrouter.ai/api/alpha/decisions');
    expect(init.headers).toMatchObject({ Authorization: 'Bearer test-runtime-key' });
    expect(request.model).toBe(OPENROUTER_MODEL_ID);
    expect(request.state.candidate.resumeText).toContain('Built TypeScript backend services');
    expect(request.state.candidate.resumeText).not.toContain('Jordan Example');
    expect(request.state.candidate.resumeText).not.toContain('jordan@example.com');
    expect(request.questions).toEqual(MATCHING_QUESTIONS);
    expect(request.questions.requiredSkills.criteria).toBeInstanceOf(Array);
    expect(result.model).toBe(OPENROUTER_MODEL_ID);
    expect(result.responseMetadata?.id).toBe('decision-1');
    expect(result.responseMetadata?.modelId).toBe('perplexity/pplx-decider-v1.3-20261112');
    expect(result.usage).toEqual({
      inputTokens: 321,
      outputTokens: 0,
      totalTokens: 321,
      costUsd: 0,
    });
  });

  it('sends a long multi-page resume once with the last page intact', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    const fetchMock = vi.fn(async (_url: string, _init: RequestInit) => Response.json(apiResponse));
    vi.stubGlobal('fetch', fetchMock);
    const resumeText = [
      'Engineering experience',
      ...Array.from(
        { length: 2000 },
        (_, i) => `Project ${i}: built and tested database services.`,
      ),
      'Final page: accessible design',
    ].join('\n');
    await createOpenRouterEvaluator(config).evaluate({
      ...input,
      candidate: { ...input.candidate, resumeText },
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const posted = JSON.parse(String(fetchMock.mock.calls[0]?.[1].body));
    expect(posted.state.candidate.resumeText).toBe(resumeText);
  });

  it('surfaces API status for shared retry classification', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => new Response('private response body must not leak', { status: 429 })),
    );
    const evaluator = createOpenRouterEvaluator(config);
    await expect(evaluator.evaluate(input)).rejects.toMatchObject({
      statusCode: 429,
      message: 'OpenRouter Decisions API returned HTTP 429',
    });
  });

  it('rejects incomplete usage rather than treating it as free', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    vi.stubGlobal(
      'fetch',
      vi.fn(
        async () =>
          new Response(JSON.stringify({ ...apiResponse, usage: undefined }), { status: 200 }),
      ),
    );
    const evaluator = createOpenRouterEvaluator(config);
    await expect(evaluator.evaluate(input)).rejects.toThrow('invalid model, answers, or usage');
  });

  it('accepts the requested model ID in the response', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    vi.stubGlobal(
      'fetch',
      vi.fn(
        async () =>
          new Response(JSON.stringify({ ...apiResponse, model: OPENROUTER_MODEL_ID }), {
            status: 200,
          }),
      ),
    );
    const evaluator = createOpenRouterEvaluator(config);
    const result = await evaluator.evaluate(input);
    expect(result.responseMetadata?.modelId).toBe(OPENROUTER_MODEL_ID);
  });

  it('rejects unrelated model IDs and negative token usage', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    const responseFor = (body: unknown) =>
      vi.fn(async () => new Response(JSON.stringify(body), { status: 200 }));

    vi.stubGlobal('fetch', responseFor({ ...apiResponse, model: 'unrelated/model' }));
    await expect(createOpenRouterEvaluator(config).evaluate(input)).rejects.toThrow(
      'invalid model, answers, or usage',
    );

    for (const tokenField of ['input_tokens', 'output_tokens'] as const) {
      vi.stubGlobal(
        'fetch',
        responseFor({
          ...apiResponse,
          usage: { ...apiResponse.usage, [tokenField]: -1 },
        }),
      );
      await expect(createOpenRouterEvaluator(config).evaluate(input)).rejects.toThrow(
        'invalid model, answers, or usage',
      );
    }
  });

  it('converts invalid JSON to a safe parse error without echoing response content', async () => {
    vi.stubEnv('OPENROUTER_API_KEY', 'test-runtime-key');
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => new Response('resume PII must not leak {', { status: 200 })),
    );
    const evaluator = createOpenRouterEvaluator(config);
    await expect(evaluator.evaluate(input)).rejects.toMatchObject({
      name: 'ModelResponseParseError',
      message: 'OpenRouter Decisions API returned invalid JSON',
    });
  });
});
