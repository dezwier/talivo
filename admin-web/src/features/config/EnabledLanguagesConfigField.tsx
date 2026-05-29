import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { MultiSelectDropdown } from '../../components/MultiSelectDropdown'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import { apiFetch } from '../../lib/api'
import {
  patchPlatformConfig,
  type PlatformConfigItem,
} from '../../lib/contracts/adminPlatformConfigContract'

type LanguageCatalogRow = {
  code: string
  name: string
}

type LanguageCatalogResponse = {
  languages: LanguageCatalogRow[]
}

async function fetchLanguagesCatalog(): Promise<LanguageCatalogResponse> {
  return apiFetch<LanguageCatalogResponse>('/api/v1/admin/languages/catalog')
}

function effectiveCodes(item: PlatformConfigItem): string[] {
  if (Array.isArray(item.effective)) {
    return item.effective.filter((code): code is string => typeof code === 'string')
  }
  return []
}

type Props = {
  item: PlatformConfigItem
  draft: string[] | undefined
  onDraftChange: (next: string[] | undefined) => void
  onReset: () => Promise<void>
  onSaveOk: (message: string) => void
  onSaveErr: (message: string) => void
}

export function EnabledLanguagesConfigField({
  item,
  draft,
  onDraftChange,
  onReset,
  onSaveOk,
  onSaveErr,
}: Props) {
  const queryClient = useQueryClient()
  const { data, isLoading, error } = useQuery({
    queryKey: adminQueryKeys.languagesCatalog(),
    queryFn: fetchLanguagesCatalog,
  })

  const saveMutation = useMutation({
    mutationFn: (updates: Record<string, unknown>) => patchPlatformConfig(updates),
    onSuccess: () => {
      void queryClient.invalidateQueries({ queryKey: adminQueryKeys.platformConfig() })
      onDraftChange(undefined)
      onSaveOk('Saved enabled languages.')
    },
    onError: (e: unknown) => {
      onSaveErr(e instanceof Error ? e.message : 'Failed to save enabled languages')
    },
  })

  const catalog = data?.languages ?? []
  const catalogCodes = catalog.map((lang) => lang.code)
  const effective = effectiveCodes(item)
  const selected = draft ?? effective
  const changed =
    draft !== undefined &&
    (draft.length !== effective.length ||
      !draft.every((code) => effective.includes(code)))

  function onSaveLanguages() {
    const allSelected =
      catalogCodes.length > 0 &&
      catalogCodes.every((code) => selected.includes(code)) &&
      selected.length === catalogCodes.length
    saveMutation.mutate({
      enabled_language_codes: allSelected ? null : [...selected].sort(),
    })
  }

  if (error) {
    return (
      <article className="config-field-card config-field-card--wide">
        <div className="config-alert config-alert--error" role="alert">
          {error instanceof Error ? error.message : 'Failed to load language catalog'}
        </div>
      </article>
    )
  }

  return (
    <article
      className={`config-field-card config-field-card--wide${
        changed ? ' config-field-card--dirty' : ''
      }${item.source === 'override' ? ' config-field-card--override' : ''}`}
    >
      <header className="config-field-header">
        <div className="config-field-title">
          <span className="config-field-label">{item.label}</span>
          {item.source === 'override' && <span className="config-field-status">Custom</span>}
        </div>
        <button type="button" className="config-reset-link" onClick={() => void onReset()}>
          Reset
        </button>
      </header>
      {item.description && <p className="config-field-description muted">{item.description}</p>}
      <div className="config-languages-row">
        <MultiSelectDropdown
          title="Enabled languages"
          options={catalog.map((lang) => ({
            value: lang.code,
            label: `${lang.name} (${lang.code})`,
          }))}
          selected={selected}
          onChange={(next) => onDraftChange(next)}
          loading={isLoading}
          disabled={saveMutation.isPending}
          allSummary="All languages"
          emptyText="None selected"
        />
        <button
          type="button"
          className="btn primary"
          disabled={!changed || saveMutation.isPending || isLoading || catalog.length === 0}
          onClick={onSaveLanguages}
        >
          {saveMutation.isPending ? 'Saving…' : 'Save languages'}
        </button>
      </div>
    </article>
  )
}
