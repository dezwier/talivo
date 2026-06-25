import { describe, expect, it } from 'vitest'
import {
  buildEnabledLanguageCodesValue,
  buildPlatformConfigUpdates,
} from './platformConfigUpdates'
import type { PlatformConfigItem } from '../../lib/contracts/adminPlatformConfigContract'

function configItem(overrides: Partial<PlatformConfigItem>): PlatformConfigItem {
  return {
    key: 'daily_free_concept_limit',
    label: 'Daily free concept limit',
    description: '',
    type: 'int',
    group: 'quotas',
    default: 10,
    effective: 10,
    source: 'default',
    min_value: null,
    max_value: null,
    updated_at: null,
    updated_by_username: null,
    ...overrides,
  }
}

describe('buildEnabledLanguageCodesValue', () => {
  it('stores sorted selected languages when only a subset is enabled', () => {
    expect(buildEnabledLanguageCodesValue(['es', 'en'], ['en', 'es', 'fr'])).toEqual([
      'en',
      'es',
    ])
  })

  it('resets to default when every catalog language is enabled', () => {
    expect(buildEnabledLanguageCodesValue(['es', 'fr', 'en'], ['en', 'es', 'fr'])).toBeNull()
  })
})

describe('buildPlatformConfigUpdates', () => {
  const items: PlatformConfigItem[] = [
    configItem({ key: 'daily_free_concept_limit', type: 'int', effective: 10 }),
    configItem({
      key: 'enabled_language_codes',
      label: 'Enabled language codes',
      type: 'json',
      group: 'languages',
      default: null,
      effective: ['en', 'es', 'fr'],
    }),
  ]

  it('includes enabled language edits in a global save payload', () => {
    expect(
      buildPlatformConfigUpdates(
        items,
        { daily_free_concept_limit: '25' },
        {},
        ['fr', 'en'],
        ['en', 'es', 'fr'],
      ),
    ).toEqual({
      daily_free_concept_limit: 25,
      enabled_language_codes: ['en', 'fr'],
    })
  })

  it('allows language-only edits to be saved globally', () => {
    expect(buildPlatformConfigUpdates(items, {}, {}, ['es'], ['en', 'es', 'fr'])).toEqual({
      enabled_language_codes: ['es'],
    })
  })

  it('resets the override when a global save enables the full catalog', () => {
    expect(
      buildPlatformConfigUpdates(items, {}, {}, ['es', 'fr', 'en'], ['en', 'es', 'fr']),
    ).toEqual({
      enabled_language_codes: null,
    })
  })
})
