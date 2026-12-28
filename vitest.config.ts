import { defineConfig } from 'vitest/config';
import example from './tools/example.config.json' with { type: 'json' };

// The tests use example settings, so they do not depend on a family's own.
export default defineConfig({
    define: { __TRACKER_CONFIG__: JSON.stringify(example) },
    test: { include: ['src/**/*.test.ts'], env: { TZ: 'America/New_York' } }
});
