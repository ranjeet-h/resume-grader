import { mkdtemp, rm, stat } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { type AppConfig, ensureOutputDirectories, loadConfig } from '../../src/config.js';
import { OPENROUTER_MODEL_ID } from '../../src/scoring/rubric.js';

const temporaryDirectories: string[] = [];

afterEach(async () => {
  vi.unstubAllEnvs();
  await Promise.all(
    temporaryDirectories
      .splice(0)
      .map((directory) => rm(directory, { recursive: true, force: true })),
  );
});

describe('evaluator configuration', () => {
  it('uses OpenRouter Decisions by default', () => {
    vi.stubEnv('SCORING_PROVIDER', '');
    vi.stubEnv('SCORING_ADAPTER_MODULE', '');
    vi.stubEnv('SCORING_MODEL_ID', '');

    const config = loadConfig('/tmp/resume-matcher-config');

    expect(config.provider).toBe('openrouter');
    expect(config.model).toBe(OPENROUTER_MODEL_ID);
    expect(config.cacheDir).toContain('/cache/providers/openrouter/');
  });

  it('rejects stale provider settings before any upload', () => {
    vi.stubEnv('SCORING_PROVIDER', 'laya-local');
    expect(() => loadConfig()).toThrow('Only OpenRouter');
    vi.stubEnv('SCORING_PROVIDER', 'openrouter');
    vi.stubEnv('SCORING_ADAPTER_MODULE', 'old-adapter.mjs');
    expect(() => loadConfig()).toThrow('Only OpenRouter');
  });
});

describe('local data directory permissions', () => {
  it('creates owner-only cache, output, and normalized directories on Unix', async () => {
    if (process.platform === 'win32') return;
    const rootDir = await mkdtemp(path.join(os.tmpdir(), 'resume-matcher-permissions-'));
    temporaryDirectories.push(rootDir);
    const config: AppConfig = {
      rootDir,
      rawDir: path.join(rootDir, 'data', 'raw'),
      normalizedDir: path.join(rootDir, 'data', 'normalized'),
      outputDir: path.join(rootDir, 'output'),
      cacheDir: path.join(rootDir, 'cache', 'openrouter'),
      provider: 'openrouter',
      model: OPENROUTER_MODEL_ID,
    };

    await ensureOutputDirectories(config);
    for (const directory of [config.normalizedDir, config.outputDir, config.cacheDir]) {
      expect((await stat(directory)).mode & 0o777).toBe(0o700);
    }
  });
});
