import { useEffect, useState, type FormEvent } from 'react'
import { updateConceptAdmin, type ConceptAdminListItem } from '../../lib/contracts/adminConceptContract'

type ConceptEditModalProps = {
  row: ConceptAdminListItem
  onClose: () => void
  onSaved: (message: string) => void
}

function fieldValue(value: string | null | undefined): string {
  return value ?? ''
}

export function ConceptEditModal({ row, onClose, onSaved }: ConceptEditModalProps) {
  const [term, setTerm] = useState(fieldValue(row.term))
  const [description, setDescription] = useState(fieldValue(row.description))
  const [exampleSentence, setExampleSentence] = useState(fieldValue(row.example_sentence))
  const [cefr, setCefr] = useState(fieldValue(row.cefr))
  const [wordType, setWordType] = useState(fieldValue(row.word_type))
  const [attribution, setAttribution] = useState(fieldValue(row.attribution))
  const [busy, setBusy] = useState(false)
  const [err, setErr] = useState<string | null>(null)

  useEffect(() => {
    setTerm(fieldValue(row.term))
    setDescription(fieldValue(row.description))
    setExampleSentence(fieldValue(row.example_sentence))
    setCefr(fieldValue(row.cefr))
    setWordType(fieldValue(row.word_type))
    setAttribution(fieldValue(row.attribution))
    setErr(null)
  }, [row])

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    if (!term.trim()) {
      setErr('Term is required')
      return
    }
    setBusy(true)
    setErr(null)
    try {
      const result = await updateConceptAdmin(row.id, {
        term: term.trim(),
        description: description.trim() || null,
        example_sentence: exampleSentence.trim() || null,
        cefr: cefr.trim() || null,
        word_type: wordType.trim() || null,
        attribution: attribution.trim() || null,
      })
      const msg = result.lemmas_regenerated
        ? `Concept updated. Regenerated lemmas for ${result.languages_regenerated} language(s).`
        : 'Concept updated.'
      onSaved(msg)
      onClose()
    } catch (e: unknown) {
      setErr(e instanceof Error ? e.message : 'Update failed')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="modal-backdrop" role="presentation" onClick={onClose}>
      <div
        className="modal modal-concept-edit"
        role="dialog"
        aria-labelledby="concept-edit-title"
        onClick={(e) => e.stopPropagation()}
      >
        <h3 id="concept-edit-title">Edit concept #{row.id}</h3>
        <form className="concept-edit-form" onSubmit={(e) => void onSubmit(e)}>
          <label>
            Term
            <input value={term} onChange={(e) => setTerm(e.target.value)} required />
          </label>
          <label>
            Description
            <textarea
              rows={4}
              value={description}
              onChange={(e) => setDescription(e.target.value)}
            />
          </label>
          <label>
            Example sentence
            <textarea
              rows={2}
              value={exampleSentence}
              onChange={(e) => setExampleSentence(e.target.value)}
            />
          </label>
          <div className="concept-edit-form-row">
            <label>
              CEFR
              <input
                value={cefr}
                onChange={(e) => setCefr(e.target.value)}
                maxLength={4}
                placeholder="A1"
              />
            </label>
            <label>
              Word type
              <input
                value={wordType}
                onChange={(e) => setWordType(e.target.value)}
                maxLength={32}
                placeholder="noun"
              />
            </label>
          </div>
          <label>
            Attribution
            <input value={attribution} onChange={(e) => setAttribution(e.target.value)} />
          </label>
          <p className="muted concept-edit-hint">
            Changing term, description, or example sentence regenerates all existing lemmas
            (same as in the app).
          </p>
          {err && <p className="error">{err}</p>}
          <div className="modal-actions">
            <button type="button" className="btn ghost" disabled={busy} onClick={onClose}>
              Cancel
            </button>
            <button type="submit" className="btn primary" disabled={busy}>
              {busy ? 'Saving…' : 'Save'}
            </button>
          </div>
        </form>
      </div>
    </div>
  )
}
