import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');

export const PROJECT_ID = 'demo-aiscend-rules';
export const BUCKET = 'demo-aiscend-rules.appspot.com';

export async function makeEnv() {
  return initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      host: '127.0.0.1',
      port: 8085,
      rules: readFileSync(process.env.FIRESTORE_RULES_FILE || path.join(root, 'database_rules.md'), 'utf8')
    },
    storage: {
      host: '127.0.0.1',
      port: 9199,
      rules: readFileSync(process.env.STORAGE_RULES_FILE || path.join(root, 'Imagestore_rules.md'), 'utf8')
    }
  });
}

export const ALICE = 'alice-uid';
export const BOB = 'bob-uid';
export const aliceToken = { email: 'alice@example.com' };
export const bobToken = { email: 'bob@example.com' };
