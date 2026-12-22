# Law Expectations

Expected **public** holidays, compiled from the holiday laws and independent of `date-holidays`
and of the engines. They catch errors in the imported data. License: CC0 1.0 (`data/LICENSE.md`).

## Format

`<COUNTRY>/<PROFILE>.json`:

```json
{
  "profile": "DE-HE",
  "sources": [{ "law": "HFeiertagsG § 1 Abs. 1", "url": "https://...", "kind": "law" }],
  "years": { "2026": [["2026-01-01", "Neujahr"]] }
}
```

- `years` lists every public holiday of the profile, sorted by date. A test requests the `public`
  type only and compares the **set of dates** per year; the German name is for readable failures.
- `sources[].kind` is `law` when the listed holidays were checked against the text of the law (or
  its amending act), and `secondary` when only an overview was available.

## Germany

`DE/generate.py` holds the reviewable table: one row per holiday and state, transcribed by hand,
plus a literal list of Easter dates. The JSON files are its output:

```sh
python3 tests/law/DE/generate.py
```

Notes:

- Years 2017–2035. October 31, 2017 was a public holiday in every state.
- `DE-BY` and `DE-BY-EVANG` exclude Assumption Day, which is a public holiday only in
  predominantly Catholic municipalities (`DE-BY-KATH`) including Augsburg (`DE-BY-A`).
- Corpus Christi in `DE-SN-BZ`, `DE-TH-UH` and `DE-TH-WAK` applies to individual municipalities
  only, not to the whole district.
- Hesse's law names "Sundays" in general, not Easter Sunday or Whit Sunday, so only Brandenburg
  lists those two.
