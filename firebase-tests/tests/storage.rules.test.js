// Firebase Storage security rules tests for every client upload path.
import { after, before, beforeEach, describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import 'firebase/compat/storage';
import { ALICE, BOB, aliceToken, bobToken, makeEnv } from './helpers.js';

let env;
const alice = () => env.authenticatedContext(ALICE, aliceToken).storage();
const bob = () => env.authenticatedContext(BOB, bobToken).storage();
const anon = () => env.unauthenticatedContext().storage();

const jpeg = (size = 1024) => new Uint8Array(size).fill(0xff);
const meta = (contentType, customMetadata) => ({ contentType, customMetadata });
const put = (storage, path, bytes, metadata) => storage.ref(path).put(bytes, metadata);

async function seedFile(path, metadata = meta('image/jpeg', {})) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await ctx.storage().ref(path).put(jpeg(), metadata);
  });
}

before(async () => { env = await makeEnv(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearStorage(); });

describe('face scan uploads users/{uid}/uploads', () => {
  const frontMeta = meta('image/jpeg', { uid: ALICE, kind: 'front', originalName: 'front.jpg' });

  it('owner can upload a front photo (ScanAnalysisService)', async () => {
    await assertSucceeds(put(alice(), `users/${ALICE}/uploads/front_abc123.jpg`, jpeg(), frontMeta));
  });

  it('another user or anonymous cannot upload into the owner path', async () => {
    await assertFails(put(bob(), `users/${ALICE}/uploads/front_abc123.jpg`, jpeg(), frontMeta));
    await assertFails(put(anon(), `users/${ALICE}/uploads/front_abc123.jpg`, jpeg(), frontMeta));
  });

  it('rejects wrong content type, oversize files, unsafe names, spoofed metadata', async () => {
    await assertFails(put(alice(), `users/${ALICE}/uploads/front_a.jpg`, jpeg(), meta('text/html', { uid: ALICE, kind: 'front' })));
    await assertFails(put(alice(), `users/${ALICE}/uploads/front_a.jpg`, jpeg(9 * 1024 * 1024), frontMeta));
    await assertFails(put(alice(), `users/${ALICE}/uploads/front_a.svg`, jpeg(), frontMeta));
    await assertFails(put(alice(), `users/${ALICE}/uploads/../x.jpg`, jpeg(), frontMeta));
    await assertFails(put(alice(), `users/${ALICE}/uploads/front_a.jpg`, jpeg(), meta('image/jpeg', { uid: BOB, kind: 'front' })));
  });

  it('existing uploads cannot be overwritten', async () => {
    await seedFile(`users/${ALICE}/uploads/front_x.jpg`);
    await assertFails(put(alice(), `users/${ALICE}/uploads/front_x.jpg`, jpeg(), frontMeta));
  });

  it('only the owner can read or delete; nobody can list', async () => {
    await seedFile(`users/${ALICE}/uploads/front_x.jpg`);
    await assertSucceeds(alice().ref(`users/${ALICE}/uploads/front_x.jpg`).getMetadata());
    await assertFails(bob().ref(`users/${ALICE}/uploads/front_x.jpg`).getMetadata());
    await assertFails(anon().ref(`users/${ALICE}/uploads/front_x.jpg`).getDownloadURL());
    await assertFails(alice().ref(`users/${ALICE}/uploads`).listAll());
    await assertFails(bob().ref(`users/${ALICE}/uploads/front_x.jpg`).delete());
    await assertSucceeds(alice().ref(`users/${ALICE}/uploads/front_x.jpg`).delete());
  });

  it('Skin Labs upload requires the UUID filename and skin-analysis kind', async () => {
    const name = 'skin_0f8fad5b-d9cb-469f-a165-70867728950e.jpg';
    await assertSucceeds(put(alice(), `users/${ALICE}/uploads/${name}`, jpeg(), meta('image/jpeg', { uid: ALICE, kind: 'skin-analysis' })));
    await assertFails(put(alice(), `users/${ALICE}/uploads/skin_bad.jpg`, jpeg(), meta('image/jpeg', { uid: ALICE, kind: 'skin-analysis' })));
  });
});

describe('backend-only staged scans', () => {
  it('clients cannot read or write users/{uid}/scans', async () => {
    await assertFails(put(alice(), `users/${ALICE}/scans/s1/front.jpg`, jpeg(), meta('image/jpeg', { uid: ALICE })));
    await seedFile(`users/${ALICE}/scans/s1/front.jpg`);
    await assertFails(alice().ref(`users/${ALICE}/scans/s1/front.jpg`).getMetadata());
  });
});

describe('daily progress photos', () => {
  const m = meta('image/jpeg', { uid: ALICE, userId: ALICE, uploadDate: '2026-10-06', source: 'daily-photo' });
  it('owner can upload and replace today; other users cannot read or write', async () => {
    await assertSucceeds(put(alice(), `users/${ALICE}/dailyPhotos/2026-10-06.jpg`, jpeg(), m));
    await assertSucceeds(put(alice(), `users/${ALICE}/dailyPhotos/2026-10-06.jpg`, jpeg(2048), m));
    await assertFails(bob().ref(`users/${ALICE}/dailyPhotos/2026-10-06.jpg`).getMetadata());
    await assertFails(put(bob(), `users/${ALICE}/dailyPhotos/2026-10-07.jpg`, jpeg(), m));
    await assertFails(put(alice(), `users/${ALICE}/dailyPhotos/notadate.jpg`, jpeg(), m));
  });
});

describe('Best Version and Mog Battle photos', () => {
  it('signed-in Best Version upload: owner only, immutable', async () => {
    const name = 'face_0F8FAD5B-D9CB-469F-A165-70867728950E.jpg';
    const m = meta('image/jpeg', { uid: ALICE, kind: 'face', originalName: 'face.jpg' });
    await assertSucceeds(put(alice(), `users/${ALICE}/best-version/${name}`, jpeg(), m));
    await assertFails(put(alice(), `users/${ALICE}/best-version/${name}`, jpeg(), m));
    await assertFails(bob().ref(`users/${ALICE}/best-version/${name}`).getMetadata());
  });

  it('Mog Battle contender upload: owner only', async () => {
    const m = meta('image/jpeg', { uid: ALICE, kind: 'image-1', originalName: 'image-1.jpg' });
    await assertSucceeds(put(alice(), `users/${ALICE}/mog-battle/image-1_ABC-123.jpg`, jpeg(), m));
    await assertFails(put(bob(), `users/${ALICE}/mog-battle/image-1_ABC-124.jpg`, jpeg(), m));
  });
});

describe('pre-login Best Version uploads (preauth)', () => {
  const deviceId = '6A1B2C3D-0000-4000-8000-000000000001-0F8FAD5B-D9CB-469F-A165-70867728950E';
  const m = meta('image/jpeg', { device_id: deviceId, kind: 'face', authType: 'preauth', originalName: 'face.jpg' });

  it('a signed-out device can upload once and fetch its own object by exact path', async () => {
    await assertSucceeds(put(anon(), `preauth/${deviceId}/best-version/face.jpg`, jpeg(), m));
    await assertSucceeds(anon().ref(`preauth/${deviceId}/best-version/face.jpg`).getMetadata());
  });

  it('cannot overwrite, delete, list, or use malformed device IDs', async () => {
    await seedFile(`preauth/${deviceId}/best-version/face.jpg`);
    await assertFails(put(anon(), `preauth/${deviceId}/best-version/face.jpg`, jpeg(), m));
    await assertFails(anon().ref(`preauth/${deviceId}/best-version/face.jpg`).delete());
    await assertFails(anon().ref('preauth').listAll());
    await assertFails(anon().ref(`preauth/${deviceId}`).listAll());
    const bad = 'a';
    await assertFails(put(anon(), `preauth/${bad}/best-version/face.jpg`, jpeg(), meta('image/jpeg', { device_id: bad, kind: 'face', authType: 'preauth' })));
  });

  it('rejects empty, oversize, non-JPEG and metadata-mismatched uploads', async () => {
    const other = '0F8FAD5B-D9CB-469F-A165-70867728950F';
    const mm = meta('image/jpeg', { device_id: other, kind: 'face', authType: 'preauth' });
    await assertFails(put(anon(), `preauth/${other}/best-version/face.jpg`, new Uint8Array(0), mm));
    await assertFails(put(anon(), `preauth/${other}/best-version/face.jpg`, jpeg(6 * 1024 * 1024), mm));
    await assertFails(put(anon(), `preauth/${other}/best-version/face.jpg`, jpeg(), meta('image/png', { device_id: other, kind: 'face', authType: 'preauth' })));
    await assertFails(put(anon(), `preauth/${other}/best-version/face.jpg`, jpeg(), meta('image/jpeg', { device_id: deviceId, kind: 'face', authType: 'preauth' })));
  });
});

describe('Ratings photos', () => {
  const photoId = '0f8fad5b-d9cb-469f-a165-70867728950e';
  const m = meta('image/jpeg', { uid: ALICE, photoId, source: 'camera', metadataStripped: 'true' });

  it('owner uploads a metadata-stripped JPEG; others cannot read it directly or list', async () => {
    await assertSucceeds(put(alice(), `ratings/${ALICE}/${photoId}.jpg`, jpeg(), m));
    await assertFails(bob().ref(`ratings/${ALICE}/${photoId}.jpg`).getMetadata());
    await assertFails(bob().ref(`ratings/${ALICE}`).listAll());
    await assertFails(put(alice(), `ratings/${ALICE}/${photoId}.jpg`, jpeg(), m));
  });

  it('rejects uploads without the metadata-stripped marker or into another user', async () => {
    await assertFails(put(alice(), `ratings/${ALICE}/abc.jpg`, jpeg(), meta('image/jpeg', { uid: ALICE, photoId: 'abc' })));
    await assertFails(put(bob(), `ratings/${ALICE}/${photoId}.jpg`, jpeg(), m));
  });
});

describe('default deny', () => {
  it('unknown paths are closed', async () => {
    await assertFails(put(alice(), 'public/anything.jpg', jpeg(), meta('image/jpeg', {})));
    await assertFails(alice().ref('').listAll());
  });
});
