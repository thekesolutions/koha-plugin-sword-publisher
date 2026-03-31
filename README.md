# SWORD Publisher - Koha Plugin

Publish bibliographic records from Koha to DSpace repositories via the [SWORDv2 protocol](http://swordapp.github.io/SWORDv2-Profile/SWORDProfile.html).

## Features

- **Publish button** on the bibliographic record detail page opens a modal wizard
- **Multi-target support**: configure multiple SWORD endpoints
- **Collection browsing**: fetches and displays the remote repository's collection tree, including sub-collections
- **File bundle**: upload multiple files, review and remove individual files before depositing
- **Configurable metadata mapping**: map MARC fields to DSpace metadata fields per target
- **Metadata preview**: review the generated metadata before depositing
- **Multipart deposit**: sends metadata (METS DSpace SIP) and files in a single SWORDv2 request
- **Deposit history**: tracks what was published where
- **URL linking**: optionally adds the repository URL back to the catalog record (856 field)

## How it works

1. A librarian views a bibliographic record and clicks **Publish**
2. A modal presents the configured SWORD targets
3. On target selection, the plugin fetches the service document and displays available collections
4. The librarian picks a collection and reviews the metadata preview
5. The librarian uploads files to a bundle (add/remove as needed)
6. A confirmation step shows target, collection, and file list before depositing
7. The plugin converts the MARC record to a METS DSpace SIP package and POSTs a SWORDv2 multipart deposit
8. The deposit receipt is displayed (success, treatment, link to repository)

## Configuration

Navigate to **Administration → Plugins → SWORD Publisher → Configure**.

Each target requires:

| Field | Description |
|-------|-------------|
| Name | Display name for the target |
| Type | Repository type (DSpace, OJS, EPrints, Other) — informational |
| Service Document URL | SWORDv2 service document endpoint |
| Username / Password | Credentials for HTTP Basic Auth (stored encrypted) |
| Attribute Mapping | JSON object mapping MARC field+subfield to DSpace metadata fields |
| Default URL Description | Text for the 856$z when linking back to the catalog record |

### Attribute mapping

The mapping is a JSON object where keys are MARC tag + subfield code and values are DSpace metadata fields in dot-notation (`schema.element.qualifier`).

#### Basic example (default mapping)

```json
{
  "245a": "dc.title",
  "100a": "dc.contributor.author",
  "700a": "dc.contributor.other",
  "520a": "dc.description.abstract",
  "260b": "dc.publisher",
  "260c": "dc.date.issued",
  "650a": "dc.subject"
}
```

#### Extended example

The mapping supports any DSpace metadata schema, not just `dc`. Use the full dot-notation `schema.element.qualifier`:

```json
{
  "245a": "dc.title",
  "100a": "dc.contributor.author",
  "700a": "dc.contributor.other",
  "520a": "dc.description.abstract",
  "260b": "dc.publisher",
  "260c": "dc.date.issued",
  "020a": "dc.identifier.isbn",
  "022a": "dc.identifier.issn",
  "650a": "dc.subject",
  "041a": "dc.language.iso",
  "300a": "dc.format.extent",
  "856u": "dc.relation.uri",
  "245c": "dc.description.statementofresponsibility",
  "246a": "dc.title.alternative",
  "490a": "dc.relation.ispartofseries",
  "651a": "dc.coverage.spatial",
  "648a": "dc.coverage.temporal",
  "653a": "dc.subject.other",
  "505a": "dc.description.tableofcontents",
  "999c": "local.koha.biblionumber",
  "942c": "local.koha.itemtype"
}
```

Note: each mapping entry handles a single MARC subfield → DSpace field relationship. For complex metadata transformations that require multi-subfield logic, conditional processing, static values, or authority record lookups, see [Conversion plugins](#todo) (planned).

### What the mapping can and cannot do

**Supported:**
- One-to-one MARC subfield to DSpace field mapping
- Any DSpace metadata schema (`dc.*`, `local.*`, `dspace.*`, custom schemas)
- Multiple MARC fields mapping to the same DSpace field (e.g. both `020a` and `022a` → `dc.identifier`)
- Automatic deduplication of identical values
- Trailing ISBD punctuation stripping (`.`, `,`, `:`, `;`)

**Not yet supported:**
- Concatenating multiple subfields (e.g. 245$a + 245$b into a single title)
- Conditional logic (e.g. only include 700$a when $e is absent)
- Static/fixed values (e.g. always add `dc.format = application/pdf`)
- Language attributes on metadata fields
- Authority record lookups for subject enrichment
- Computed values (e.g. generating `dc.description.fil` from author names)

These advanced cases are tracked in issue [#5](https://github.com/thekesolutions/koha-plugin-sword-publisher/issues/5) (conversion plugins).

## API Endpoints

All endpoints are under `/api/v1/contrib/sword/` and require `editcatalogue` permission.

| Method | Path | Description |
|--------|------|-------------|
| GET | `/targets` | List configured targets |
| GET | `/targets/dropdown` | Minimal target list for the publish wizard |
| GET | `/targets/{target_id}/collections` | Fetch collection tree from service document |
| POST | `/targets/{target_id}/sub-collections` | Fetch nested sub-collection tree |
| GET | `/biblios/{biblio_id}/metadata-preview` | Preview metadata that would be deposited |
| POST | `/biblios/{biblio_id}/publish` | Deposit metadata + files to a collection |
| POST | `/biblios/{biblio_id}/urls` | Add a URL (856 field) to the catalog record |
| GET | `/deposits` | List deposit history |

## Requirements

- Koha 22.11+
- Perl modules: `XML::LibXML`, `XML::Writer`, `Archive::Zip`, `Module::Load`, `Mojo::UserAgent` (all typically available in Koha installations)

## Development

### Building the KPZ

```bash
npm install
npx gulp build
```

### Release workflow

```bash
# Bump version (updates package.json and creates a git tag)
npm version patch   # or minor, major

# Push with tags to trigger CI release
git push --follow-tags
```

CI will run tests against multiple Koha versions. When a version tag (`v*.*.*`) is pushed to `main`, the release job builds the KPZ and creates a GitHub release.

### Running tests

```bash
# In a KTD environment
ktd --name sword --shell --run "
  cd /kohadevbox/plugins/sword-publisher &&
  export PERL5LIB=\$PERL5LIB:Koha/Plugin/Com/Theke/SWORDPublisher/lib:. &&
  prove -v t/
"
```

## TODO

- [ ] Conversion plugins: introduce a hook so separate plugins can register type-specific metadata converters (e.g. multi-subfield concatenation, static values, authority lookups) ([#5](https://github.com/thekesolutions/koha-plugin-sword-publisher/issues/5))
- [ ] Batch publishing: publish multiple records at once via a tool interface ([#8](https://github.com/thekesolutions/koha-plugin-sword-publisher/issues/8))

## License

This plugin is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation; either version 3 of the License, or (at your option) any later version.
