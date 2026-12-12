import { createHash } from 'node:crypto';
import { chmod, mkdir } from 'node:fs/promises';
import path from 'node:path';
import { config as loadDotEnv } from 'dotenv';
import { DEFAULT_MODEL_ID } from './scoring/rubric.js';

loadDotEnv({ quiet: true });

export type ScoringProviderId = string;

export interface AppConfig {
  rootDir: string;
  rawDir: string;
  normalizedDir: string;
  outputDir: string;
  cacheDir: string;
  provider: ScoringProviderId;
  model: string;
}

export function loadConfig(rootDir = process.cwd()): AppConfig {
  const provider = process.env.SCORING_PROVIDER?.trim() || 'openrouter';
  if (
    provider !== 'openrouter' ||
    process.env.SCORING_ADAPTER_MODULE?.trim() ||
    (process.env.SCORING_MODEL_ID?.trim() &&
      process.env.SCORING_MODEL_ID.trim() !== DEFAULT_MODEL_ID)
  ) {
    throw new Error(
      'Only OpenRouter Decider is supported. Review your scoring settings before sending data to OpenRouter.',
    );
  }
  const model = DEFAULT_MODEL_ID;
  const modelCacheId = createHash('sha256').update(model).digest('hex').slice(0, 16);
  return {
    rootDir,
    model,
    provider,
    rawDir: path.join(rootDir, 'data', 'raw'),
    normalizedDir: path.join(rootDir, 'data', 'normalized'),
    outputDir: path.join(rootDir, 'output'),
    cacheDir: path.join(rootDir, 'cache', 'providers', provider, modelCacheId),
  };
}

export async function ensureOutputDirectories(config: AppConfig): Promise<void> {
  const directories = [config.normalizedDir, config.outputDir, config.cacheDir];
  await Promise.all(
    directories.map(async (directory) => {
      await mkdir(directory, { recursive: true, mode: 0o700 });
      if (process.platform !== 'win32') await chmod(directory, 0o700);
    }),
  );
}
