// Exact plan IDs for the Antigravity (agy) host. A plan names a base ID and a
// separate effort; an agy session ID carries the effort as a suffix
// (`gemini-4-neon-high`) and is never a plan ID.
export const ANTIGRAVITY_MODELS = ['gemini-4-hydrogen', 'gemini-4-neon', 'gemini-4-carbon']
export const ANTIGRAVITY_TIERS = { 'gemini-4-hydrogen': 2, 'gemini-4-neon': 3, 'gemini-4-carbon': 3 }
export const ANTIGRAVITY_EFFORTS = {
  'gemini-4-hydrogen': ['low', 'medium', 'high', 'xhigh'],
  'gemini-4-neon': ['low', 'medium', 'high', 'xhigh'],
  'gemini-4-carbon': ['low', 'medium', 'high'],
}
// gemini-4-carbon is premium: one review at high took 9% of the five-hour
// subscription quota against 1% on gemini-4-neon (2026-12-18). It is an
// explicit rung only, never reached by default escalation.
export const ANTIGRAVITY_PREMIUM = ['gemini-4-carbon']
export const ANTIGRAVITY_LADDER_ORDER = ['gemini-4-hydrogen', 'gemini-4-neon']
export const isAntigravity = model => ANTIGRAVITY_MODELS.includes(model)
export const defaultAntigravityLadder = model => {
  const i = ANTIGRAVITY_LADDER_ORDER.indexOf(model)
  return i === -1 ? [] : ANTIGRAVITY_LADDER_ORDER.slice(i + 1)
}
export const parseSessionModel = modelName => {
  if (typeof modelName !== 'string') return { model: '', effort: 'unknown' }
  const m = /^(.*)-(low|medium|high|xhigh|max|none)$/.exec(modelName)
  return m ? { model: m[1], effort: m[2] } : { model: modelName, effort: 'unknown' }
}
