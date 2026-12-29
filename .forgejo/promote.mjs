#!/usr/bin/env node
// Promotes a build from the canary channel to production (.forgejo/workflows/
// promote.yml, README "Channels"): points the registry's `production` (and
// `production-arm64`) tags at an image that's already published. Nothing is
// rebuilt or pushed again: the tag gets the same manifest, byte for byte, so
// the digest, and the signature made for it, stay as they were on canary.
//
// Checks everything before moving anything: that both architectures' images
// exist and were built from the same commit, are signed, and aren't older than
// production's. Needs only node, no container tools.
//
// Env:
//   BUILD        what to promote: a tag of the image without -arm64: canary
//                (what canary serves now), a release (v0.1.20), a commit's
//                first 12 digits, or a date (20261229)
//   ARCH         both (default) | amd64 | arm64
//   ALLOW_OLDER  true: production may go back to an older build
//   DRY_RUN      true: only check, and say what it would do
//   REGISTRY_USER, REGISTRY_TOKEN  a Forgejo token with package write access
//                (without them, a dry run reads the public image)
import {createHash} from 'node:crypto';
import {appendFileSync} from 'node:fs';

const REGISTRY = process.env.REGISTRY_URL || 'https://forge.in.quineglobal.com';
const REPO = 'quine-global/quine-linux';
// Where installed systems pull from, and look for signatures
// (overlay/etc/containers/registries.d/quine-linux.yaml).
const PUBLIC = 'https://registry.quineglobal.com';
const PUBLIC_REPO = 'quine-linux';
const SIGSTORE = 'https://s3.quineglobal.com/quine-linux/sigstore';
const CHANNEL = 'production';
const SUFFIX = {amd64: '', arm64: '-arm64'};
const MANIFEST = 'application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json';

const build = (process.env.BUILD || 'canary').trim();
const arch = process.env.ARCH || 'both';
const allowOlder = process.env.ALLOW_OLDER === 'true';
const dryRun = process.env.DRY_RUN === 'true';
const {REGISTRY_USER: user, REGISTRY_TOKEN: password} = process.env;

class Stop extends Error {}
const stop = (message) => {
  throw new Stop(message);
};

const request = async (url, options = {}) => {
  for (let attempt = 1; ; attempt++) {
    try {
      const res = await fetch(url, {...options, signal: AbortSignal.timeout(60_000)});
      if (res.status < 500 || attempt === 4) return res;
      await res.body?.cancel();
    } catch (err) {
      if (attempt === 4) stop(`${url}: ${err.cause?.message || err.message}`);
    }
    await new Promise((resolve) => setTimeout(resolve, attempt * 3000));
  }
};

// A registry's token for the image; anonymous without a login.
const login = async (base, repo, actions, basic) => {
  const url = `${base}/v2/token?service=container_registry&scope=repository:${repo}:${actions}`;
  const res = await request(url, {headers: basic ? {Authorization: `Basic ${basic}`} : {}});
  if (!res.ok) stop(`logging in to ${base}: HTTP ${res.status}`);
  return (await res.json()).token;
};

const sha256 = (bytes) => `sha256:${createHash('sha256').update(bytes).digest('hex')}`;

// A tag's manifest, as the registry has it, and what its image says about
// itself; null if there's no such tag.
const image = async (r, tag) => {
  const headers = {Authorization: `Bearer ${r.token}`, Accept: MANIFEST};
  const res = await request(`${r.base}/v2/${r.repo}/manifests/${tag}`, {headers});
  if (res.status === 404) return null;
  if (!res.ok) stop(`${tag}: HTTP ${res.status}`);
  const bytes = Buffer.from(await res.arrayBuffer());
  const manifest = JSON.parse(bytes);
  if (!manifest.config) stop(`${tag} isn't a single image`);
  const blob = await request(`${r.base}/v2/${r.repo}/blobs/${manifest.config.digest}`, {headers});
  if (!blob.ok) stop(`${tag}'s config: HTTP ${blob.status}`);
  const config = await blob.json();
  const labels = config.config?.Labels || {};
  return {
    tag,
    bytes,
    type: res.headers.get('content-type') || manifest.mediaType,
    digest: sha256(bytes),
    arch: config.architecture,
    created: new Date(config.created),
    version: labels['org.opencontainers.image.version'] || '?',
    revision: labels['org.opencontainers.image.revision'] || ''
  };
};

const describe = (i) => `${i.version}, commit ${i.revision.slice(0, 12)}, built ${i.created.toISOString().slice(0, 16)}Z`;

const main = async () => {
  if (!/^[\w][\w.+-]*$/.test(build)) stop(`"${build}" isn't an image tag`);
  if (build.endsWith('-arm64')) stop('give the tag without -arm64: ARCH says which architectures');
  if (build === CHANNEL) stop(`${CHANNEL} is what this moves: name a build`);
  if (arch !== 'both' && !(arch in SUFFIX)) stop(`ARCH is both, amd64 or arm64, not "${arch}"`);
  if (!dryRun && !(user && password)) stop('REGISTRY_USER and REGISTRY_TOKEN are needed to promote');

  const authed = Boolean(user && password);
  const base = authed ? REGISTRY : PUBLIC;
  const repo = authed ? REPO : PUBLIC_REPO;
  const basic = authed && Buffer.from(`${user}:${password}`).toString('base64');
  const r = {base, repo, token: await login(base, repo, dryRun ? 'pull' : 'pull,push', basic)};

  const archs = arch === 'both' ? Object.keys(SUFFIX) : [arch];
  const plan = await Promise.all(
    archs.map(async (a) => {
      const [from, now] = await Promise.all([
        image(r, build + SUFFIX[a]),
        image(r, CHANNEL + SUFFIX[a])
      ]);
      return {a, to: CHANNEL + SUFFIX[a], from, now};
    })
  );

  for (const {a, to, from, now} of plan) {
    if (!from) stop(`there's no ${build}${SUFFIX[a]} image. Its build may have failed or still be running.`);
    if (from.arch !== a) stop(`${from.tag} is an ${from.arch} image, not ${a}`);
    console.log(`${a}: ${from.tag} is ${describe(from)}\n  ${from.digest}`);
    console.log(`  ${to} now: ${now ? describe(now) : 'nothing yet'}`);
    // Installed systems refuse an image without its signature.
    const sig = `${SIGSTORE}/${PUBLIC_REPO}@${from.digest.replace(':', '=')}/signature-1`;
    const signed = await request(sig, {method: 'HEAD'});
    if (!signed.ok) stop(`${from.tag} has no signature (HTTP ${signed.status} for ${sig}): installed systems would refuse it`);
    if (now && from.created < now.created && !allowOlder) {
      stop(`${from.tag} is older than what ${to} has. To take ${CHANNEL} back to it anyway, tick "allow older".`);
    }
  }
  const revisions = new Set(plan.map((p) => p.from.revision));
  if (revisions.size > 1) {
    stop(
      `${build} is a different commit on each architecture (${plan
        .map((p) => `${p.a} ${p.from.revision.slice(0, 12)}`)
        .join(', ')}): one is probably still building. Wait for it, or name a build both have, e.g. a release (v0.1.20).`
    );
  }

  // The same commit, but each build takes Fedora's newest packages.
  const times = plan.map((p) => p.from.created.getTime());
  if (Math.max(...times) - Math.min(...times) > 24 * 3600_000) {
    console.log(`::warning::${build}'s two images were built over a day apart, so their packages differ`);
  }

  const moved = plan.filter((p) => p.now?.digest !== p.from.digest);
  if (!moved.length) return `${CHANNEL} already has ${build} (${plan[0].from.version}): nothing to do.`;
  if (dryRun) return `Dry run: would promote ${moved.map((p) => `${p.from.tag} (${p.from.version}) to ${p.to}`).join(', ')}.`;

  for (const {to, from} of moved) {
    const res = await request(`${r.base}/v2/${r.repo}/manifests/${to}`, {
      method: 'PUT',
      headers: {Authorization: `Bearer ${r.token}`, 'Content-Type': from.type},
      body: from.bytes
    });
    if (!res.ok) stop(`tagging ${to}: HTTP ${res.status} ${(await res.text()).trim()}`);
    console.log(`${to} = ${from.digest}`);
  }

  // What installed systems get, through the public name.
  const pub = {base: PUBLIC, repo: PUBLIC_REPO, token: await login(PUBLIC, PUBLIC_REPO, 'pull')};
  for (const {to, from} of moved) {
    const served = await image(pub, to);
    if (served?.digest !== from.digest) {
      stop(`${PUBLIC}/${PUBLIC_REPO}:${to} serves ${served?.digest || 'nothing'}, not ${from.digest}: check petersweb-infra's edge.nix`);
    }
  }
  return `Promoted ${build} (${moved.map((p) => `${p.a} ${p.from.version}`).join(', ')}) to ${CHANNEL}.`;
};

try {
  const result = await main();
  console.log(`\n${result}`);
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${result}\n`);
} catch (err) {
  if (!(err instanceof Stop)) throw err;
  console.error(`::error::${err.message}`);
  process.exitCode = 1;
}
