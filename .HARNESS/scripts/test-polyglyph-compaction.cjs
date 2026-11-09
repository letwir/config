const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const Module = require('node:module');
const path = require('node:path');

const sourcePath = path.join(process.cwd(), 'extensions', 'polyglyph-compaction.ts');
let source = fs.readFileSync(sourcePath, 'utf8');
source = source.replace(/import \{[\s\S]*?\} from "@earendil-works\/pi-coding-agent";\n/, '');
source = source.replace('import { readFileSync } from "node:fs";', '');
source = source.replace('export default function (pi: ExtensionAPI) {', 'function extensionFactory(pi) {');
source = source.replace(/\n\}\s*$/, '\n}\nglobalThis.extensionFactory = extensionFactory;');
source = Module.stripTypeScriptTypes(source, { mode: 'strip' });

const valid = '[SIGMA/1]\n<∑>\n∴ current task state\n</∑>';
const specText = '# POLYGLYPH\ncodec fixture';
function run({ spec = specText, stopReason = 'stop', output = valid, aborted = false, error = null } = {}) {
  let handler;
  let calls = 0;
  let completionArgs;
  const notifications = [];
  const context = {
    HOME: '/fixture',
    USERPROFILE: '/fixture',
    process: { env: { HOME: '/fixture' } },
    readFileSync(file, encoding) {
      assert.equal(file, '/fixture/.harness/POLYGLYPH.md');
      assert.equal(encoding, 'utf-8');
      if (error) throw error;
      return spec;
    },
    convertToLlm: (messages) => messages,
    serializeConversation: () => 'serialized transcript',
    estimateTokens: () => 17,
    Date,
  };
  vm.createContext(context);
  vm.runInContext(source, context);
  context.extensionFactory({ on(name, fn) { if (name === 'session_before_compact') handler = fn; } });
  const event = {
    preparation: {
      messagesToSummarize: [], turnPrefixMessages: [], previousSummary: '[SIGMA/1]\n<∑>\n∴ old state\n<read-files>\nold.ts\n</read-files>\n<modified-files>\nchanged.ts\n</modified-files>\n</∑>',
      fileOps: { read: new Set(['new-read.ts']), written: new Set(), edited: new Set(['new-edit.ts']) },
      tokensBefore: 91, firstKeptEntryId: 'entry-7', isSplitTurn: false,
    },
    customInstructions: 'custom payload', reason: 'manual', signal: { aborted },
  };
  const ctx = {
    model: { provider: 'mock', id: 'model' },
    modelRegistry: { async complete(...args) { calls++; completionArgs = args; return { stopReason, errorMessage: 'mock error', content: [{ type: 'text', text: output }], usage: { input: 2, output: 3 } }; } },
    ui: { notify(...args) { notifications.push(args); } },
  };
  return Promise.resolve(handler(event, ctx)).then(result => ({ result, calls, completionArgs, notifications }));
}

(async () => {
  const ok = await run();
  assert.equal(ok.calls, 1);
  assert.equal(ok.result.compaction.firstKeptEntryId, 'entry-7');
  assert.equal(ok.result.compaction.tokensBefore, 91);
  assert.deepEqual(ok.result.compaction.usage, { input: 2, output: 3 });
  const [model, request] = ok.completionArgs;
  assert.equal(model.id, 'model');
  assert.match(request.systemPrompt, /\[SIGMA\/1\]\n<∑>\n∴ state\n<\/∑>/);
  assert.match(request.systemPrompt, /No preface, fence/);
  const prompt = request.messages[0].content[0].text;
  assert.match(prompt, /# POLYGLYPH\ncodec fixture/);
  assert.match(prompt, /envelope=sigma1/);
  assert.doesNotMatch(prompt, /envelope=\n\[SIGMA\/1\]/);
  assert.match(prompt, /<serialized-conversation>\nserialized transcript/);
  assert.match(ok.result.compaction.summary, /<read-files>\nnew-read\.ts\nold\.ts/);
  assert.match(ok.result.compaction.summary, /<modified-files>\nchanged\.ts\nnew-edit\.ts/);

  for (const badSpec of [null, 'bad\r\nline\rbare']) {
    const result = await run({ spec: badSpec ?? undefined, error: badSpec === null ? new Error('missing') : null });
    assert.equal(result.result.cancel, true);
    assert.equal(result.calls, 0);
  }
  for (const output of ['<∑>\n∴ state\n</∑>', '```\n' + valid + '\n```', 'Preface\n' + valid]) {
    const result = await run({ output });
    assert.equal(result.result.cancel, true);
    assert.equal(result.calls, 1);
  }
  for (const stopReason of ['length', 'error', 'aborted']) {
    const result = await run({ stopReason });
    assert.equal(result.result.cancel, true);
    assert.equal(result.calls, 1);
  }
  const aborted = await run({ aborted: true });
  assert.equal(aborted.result.cancel, true);
  assert.equal(aborted.calls, 1);

  console.log('PASS: mocked compaction event contract (template/spec, fail-closed paths, persistence, history)');
})().catch(error => { console.error(error); process.exitCode = 1; });
