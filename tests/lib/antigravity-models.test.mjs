import assert from 'node:assert/strict'
import { test } from 'node:test'
import { parseSessionModel, defaultAntigravityLadder } from '../../plugins/orchestration/skills/multi-model/references/antigravity-models.mjs'

test('parseSessionModel splits one trailing effort suffix', () => {
  assert.deepEqual(parseSessionModel('gemini-4-neon-high'), { model: 'gemini-4-neon', effort: 'high' })
  assert.deepEqual(parseSessionModel('claude-opus-5-5-low'), { model: 'claude-opus-5-5', effort: 'low' })
})

test('parseSessionModel leaves a name without a suffix unchanged', () => {
  assert.deepEqual(parseSessionModel('gemini-pro-orchestrator'), { model: 'gemini-pro-orchestrator', effort: 'unknown' })
  assert.deepEqual(parseSessionModel(undefined), { model: '', effort: 'unknown' })
})

test('defaultAntigravityLadder lists the rungs after the model', () => {
  // gemini-4-carbon is premium: never reached by default escalation.
  assert.deepEqual(defaultAntigravityLadder('gemini-4-hydrogen'), ['gemini-4-neon'])
  assert.deepEqual(defaultAntigravityLadder('gemini-4-neon'), [])
  assert.deepEqual(defaultAntigravityLadder('gemini-4-carbon'), [])
  assert.deepEqual(defaultAntigravityLadder('nope'), [])
})
