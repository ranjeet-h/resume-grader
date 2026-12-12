import { stdin, stdout } from 'node:process';
import { text } from 'node:stream/consumers';
import { loadConfig } from './config.js';
import { normalizeCandidate } from './normalization/resume.js';
import { EvaluationCache } from './pipeline/cache.js';
import { classifyError } from './providers/errors.js';
import { createOpenRouterEvaluator } from './providers/openrouter.js';

// The native app keeps filenames on the Mac. Neither document travels in argv.
async function grade() {
  const { description, resumeText, appKey } = JSON.parse(await text(stdin));
  const input = {
    job: { id: 'desktop-job', description },
    candidate: { id: 'desktop-resume', source: 'custom' as const, resumeText },
  };
  if (normalizeCandidate(input.candidate).resumeText.length < 40) {
    return { error: 'Too little readable text. Try a clearer scan or a TXT file.' };
  }
  const config = loadConfig();
  const cache = new EvaluationCache(config.cacheDir, config.model);
  let result = await cache.get(input);
  if (!result) {
    if (!appKey?.trim()) return { error: 'Add an OpenRouter key in Settings.' };
    process.env.OPENROUTER_API_KEY = appKey;
    result = await createOpenRouterEvaluator(config).evaluate(input);
    await cache.set(input, result);
  }
  const d = result.dimensions;
  return {
    score: result.compositeScore,
    cached: result.cached,
    skills: d.requiredSkills.normalizedScore,
    experience: d.relevantExperience.normalizedScore,
    seniority: d.seniority.normalizedScore,
    domain: d.domainMatch.normalizedScore,
    mustHaves: d.mustHaves.probability,
  };
}

function message(error: unknown) {
  switch (classifyError(error).errorType) {
    case 'rate_limit':
      return 'OpenRouter rate limit reached. Wait before trying again.';
    case 'authentication':
      return 'OpenRouter denied access. Check the key and account settings.';
    case 'timeout':
      return 'OpenRouter timed out. No automatic retry was made.';
    case 'validation':
      return 'OpenRouter rejected this input. Check the text and document length.';
    case 'parse':
      return 'Decider returned an incomplete or invalid score.';
    default:
      return error instanceof Error && error.message.startsWith('Only OpenRouter')
        ? error.message
        : 'Could not grade. Check your connection, project settings and cache permissions.';
  }
}
async function main() {
  if (process.argv[2] === '--preview') {
    const resumeText = await text(stdin);
    const candidate = normalizeCandidate({ id: 'preview', source: 'custom', resumeText });
    stdout.write(candidate.resumeText);
    return;
  }
  if (process.argv[2] !== '--grade') throw new Error('Specify a desktop action.');
  const result = await grade();
  stdout.write(JSON.stringify(result));
}
main().catch((error) => stdout.write(JSON.stringify({ error: message(error) })));
