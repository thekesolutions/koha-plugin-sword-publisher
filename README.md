# SWORD Publisher - Koha Plugin

Publish bibliographic records from Koha to institutional repositories (DSpace, OJS, EPrints, etc.) via the [SWORDv2 protocol](http://swordapp.github.io/SWORDv2-Profile/SWORDProfile.html).

## Features

- **Publish button** on the bibliographic record detail page opens a modal wizard
- **Multi-target support**: configure multiple SWORD endpoints (DSpace, OJS, EPrints, etc.)
- **Collection browsing**: fetches and displays the remote repository's collection tree from the SWORD service document
- **File upload**: attach one or more files to the deposit (packaged as SimpleZip)
- **Configurable metadata mapping**: map MARC fields to Dublin Core terms per target
- **Multipart deposit**: sends metadata (Atom Entry with DC terms) and files in a single SWORDv2 request

## How it works

1. A librarian views a bibliographic record and clicks **Publish**
2. A modal presents the configured SWORD targets
3. On target selection, the plugin fetches the service document and displays available collections
4. The librarian picks a collection, optionally uploads files, and clicks **Deposit**
5. The plugin converts the MARC record to an Atom Entry using the target's attribute mapping, packages files into a ZIP, and POSTs a SWORDv2 multipart deposit
6. The deposit receipt is displayed (success, treatment, link to repository)

## Configuration

Navigate to **Administration → Plugins → SWORD Publisher → Configure**.

Each target requires:

| Field | Description |
|-------|-------------|
| Name | Display name for the target |
| Type | Repository type (DSpace, OJS, EPrints, Other) — informational |
| Service Document URL | SWORDv2 service document endpoint |
| Username / Password | Credentials for HTTP Basic Auth |
| Default Packaging | Packaging format IRI (default: `http://purl.org/net/sword/package/SimpleZip`) |
| Attribute Mapping | JSON object mapping MARC field+subfield to DC elements |

### Attribute mapping example

```json
{
  "245a": "dcterms:title",
  "100a": "dcterms:creator",
  "700a": "dcterms:contributor",
  "520a": "dcterms:description",
  "260b": "dcterms:publisher",
  "260c": "dcterms:date",
  "650a": "dcterms:subject"
}
```

Keys are MARC tag + subfield code (e.g. `245a`). Values are Dublin Core qualified element names.

## API Endpoints

All endpoints are under `/api/v1/contrib/sword/` and require `editcatalogue` permission.

| Method | Path | Description |
|--------|------|-------------|
| GET | `/targets` | List configured targets |
| GET | `/targets/{target_id}/collections` | Fetch collection tree from service document |
| POST | `/biblios/{biblio_id}/publish` | Deposit metadata + files to a collection |

## Requirements

- Koha 22.11+
- Perl modules: `XML::LibXML`, `XML::Writer`, `Archive::Zip`, `Mojo::UserAgent` (all typically available in Koha installations)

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

- [ ] Sub-collection browsing: lazy-load nested `sword:service` references in the collection tree
- [ ] Deposit history: store deposit receipts in a plugin table for tracking what was published where
- [ ] Credential encryption: encrypt stored passwords using Koha's encryption facilities
- [ ] Test connection button on the configuration page
- [ ] Conversion plugins: introduce a hook so separate plugins can register type-specific metadata converters (e.g. OJS-specific DC quirks)
- [ ] SWORDv3 support: the current implementation targets v2; v3 is JSON-based and would need an alternative client
- [ ] Metadata preview: show the generated Atom Entry before depositing
- [ ] Batch publishing: publish multiple records at once via a tool interface
- [ ] OPAC integration: allow patrons to trigger deposits from the OPAC detail page (with appropriate permissions)

## License

This plugin is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation; either version 3 of the License, or (at your option) any later version.
