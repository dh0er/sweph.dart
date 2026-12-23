// Runs assets/sweph.wasm with the bundled ephemeris files:
//   node --test test/wasm/*.test.mjs
//
// Reference positions: swetest 2.10.03 with the full ephemeris files
// (geocentric, tropical, degrees).
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { test } from 'node:test';

const assets = new URL('../../assets/', import.meta.url);
const SUN = 0, MOON = 1, NEPTUNE = 8, CHIRON = 15, PHOLUS = 16, CERES = 17, VESTA = 20;
const SWIEPH = 2, SPEED = 256;

async function sweph(files) {
  const module = await WebAssembly.compile(readFileSync(new URL('sweph.wasm', assets)));
  assert.deepEqual(WebAssembly.Module.imports(module), []);
  const { exports: x } = await WebAssembly.instantiate(module, {});
  x.__wasm_call_ctors();
  const memory = () => new Uint8Array(x.memory.buffer);
  const copy = (bytes) => {
    const at = x.malloc(bytes.length + 1);
    assert.notEqual(at, 0, 'out of wasm memory');
    memory().set(bytes, at);
    memory()[at + bytes.length] = 0;
    return at;
  };
  const text = (value) => copy(Buffer.from(value));
  const write = (name, bytes, force = 0) => x.write_file(text(name), copy(bytes), bytes.length, force);
  for (const file of files) {
    assert.equal(write(`ephe/${file}`, readFileSync(new URL(`ephe/${file}`, assets))), 1);
  }
  x.swe_set_ephe_path(text('ephe'));
  const out = x.malloc(48);
  const error = x.malloc(256);
  return {
    write,
    calc(jd, body) {
      memory()[error] = 0;
      const flags = x.swe_calc_ut(jd, body, SWIEPH | SPEED, out, error);
      const m = memory();
      let end = error;
      while (m[end]) end++;
      return {
        flags,
        longitude: new Float64Array(x.memory.buffer, out, 1)[0],
        error: Buffer.from(m.slice(error, end)).toString(),
      };
    },
  };
}

function expectPosition(result, longitude, arcseconds = 0.1) {
  assert.ok(result.flags >= 0, result.error);
  assert.ok(result.flags & SWIEPH, 'fell back to the Moshier model');
  const off = Math.abs(((result.longitude - longitude + 540) % 360) - 180) * 3600;
  assert.ok(off < arcseconds, `${result.longitude} instead of ${longitude}`);
}

const base = ['seas_18.se1', 'semo_18.se1', 'sepl_18.se1'];
const all = readdirSync(new URL('ephe/', assets)).filter((name) => name.endsWith('.se1'));

test('dates in the last segment of a file are calculated', async () => {
  const swe = await sweph(base);
  // 30 December 2399, 12:00 UT. The segment of the barycentric Sun from
  // 10 January 2399 on ends with the last byte of sepl_18.se1.
  const jd = 2597640;
  expectPosition(swe.calc(jd, SUN), 278.2522695);
  expectPosition(swe.calc(jd, CHIRON), 317.5270935);
  // And nothing is left behind for other charts: 1 January 1990.
  expectPosition(swe.calc(2447892.5, SUN), 280.3045);
  expectPosition(swe.calc(2447892.5, CHIRON), 103.8475, 0.5);
});

test('every bundled file fits into memory and is used', async () => {
  const swe = await sweph(all);
  // 20 May 1650, 12:00 UT.
  expectPosition(swe.calc(2323850, CHIRON), 146.2683466);
  expectPosition(swe.calc(2323850, CERES), 161.1049474);
  expectPosition(swe.calc(2323850, PHOLUS), 257.4458794);
  // One date in each file, and the days around each change of files.
  const starts = [625307.5, 844457.5, 1063607.5, 1282757.5, 1501907.5, 1721057.5,
    1940207.5, 2159357.5, 2378496.5, 2597641.5, 2816787.5];
  for (const [index, start] of starts.entries()) {
    const days = index === 0 ? [400, 100000] : [-3, -0.1, 0.1, 3, 300];
    for (const day of days) {
      for (const body of [SUN, NEPTUNE, CERES, VESTA]) {
        const result = swe.calc(start + day, body);
        assert.ok(result.flags >= 0 && result.flags & SWIEPH, `${body} at ${start + day}: ${result.error}`);
      }
    }
  }
});

test('a file that is cut off gives an error, not a crash', async () => {
  const swe = await sweph(['semo_18.se1', 'sepl_18.se1']);
  const file = readFileSync(new URL('ephe/seas_18.se1', assets));
  assert.equal(swe.write('ephe/seas_18.se1', file.subarray(0, file.length - 60000)), 1);
  for (let day = 0; day < 220000; day += 5000) {
    swe.calc(2378500.5 + day, VESTA);
  }
  expectPosition(swe.calc(2447892.5, SUN), 280.3045);
});

test('write_file overwrites only when it is told to', async () => {
  const swe = await sweph(base);
  const cut = readFileSync(new URL('ephe/semo_18.se1', assets)).subarray(0, 100);
  assert.equal(swe.write('ephe/semo_18.se1', cut), 1);
  expectPosition(swe.calc(2447892.5, MOON), 326.5573, 1);
  assert.equal(swe.write('ephe/seas_18.se1', cut, 1), 1);
  assert.equal(swe.write('ephe/seas_18.se1', cut, 1), 1);
  assert.ok(swe.calc(2447892.5, CHIRON).flags < 0);
  // A search for a missing file ends.
  assert.ok(swe.calc(2323850, CHIRON).flags < 0);
  assert.equal(swe.write(`ephe/${'x'.repeat(40)}`, cut), 0);
});
