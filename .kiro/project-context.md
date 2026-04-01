# SWORD Publisher — Project Context

## What this is

A Koha plugin that publishes bibliographic records to DSpace repositories via SWORDv2. Built by Theke Solutions. Private project, unreleased — breaking changes are acceptable.

- **Repo**: `thekesolutions/koha-plugin-sword-publisher`
- **License**: GPL-3.0
- **Current version**: 1.0.1 (1.0.2 pending release)
- **Requires**: Koha 22.11+

## Architecture

```
Koha/Plugin/Com/Theke/
├── SWORDPublisher.pm              # Plugin entry point (install, configure, hooks)
└── SWORDPublisher/
    ├── Controller.pm              # REST API controller (Mojolicious)
    ├── openapi.json               # OpenAPI spec for /api/v1/contrib/sword/*
    ├── configure.tt               # Admin config page (TT + jQuery)
    ├── intranet.js                # Publish wizard modal (vanilla JS + Bootstrap 5)
    ├── intranet.css               # Wizard styles
    └── lib/
        ├── Koha/Schema/Result/
        │   └── KohaPluginComThekeSwordpublisherTarget.pm  # DBIC result class
        └── SWORD/Publisher/
            ├── Client.pm          # SWORDv2 HTTP client (Mojo::UserAgent)
            ├── MetadataConverter.pm  # MARC → Atom Entry with DIM fields
            ├── Packager.pm        # Packager factory (lazy-loads subclasses)
            ├── Packager/
            │   └── METSDSpaceSIP.pm  # METS/DIM packaging for DSpace
            ├── Target.pm          # Koha::Object for targets table
            ├── Targets.pm         # Koha::Objects set for targets
            ├── Deposit.pm         # Koha::Object for deposits table
            └── Deposits.pm        # Koha::Objects set for deposits
```

## Key design decisions

- **DSpace-only focus** (as of 1.0.2): SimpleZip was removed. Only METSDSpaceSIP packaging remains. The metadata pipeline uses DSpace DIM dot-notation (`dc.element.qualifier`) rather than generic Dublin Core.
- **Metadata flow**: MARC record → `MetadataConverter` produces Atom Entry with `<dcterms:field dim="dc.title">` elements → `METSDSpaceSIP` reads the `dim` attribute to emit `<dim:field>` elements in the METS XML. The mapping is fully configurable per target.
- **Converter plugins**: targets can optionally use a dedicated Koha plugin (implementing `generate_sword_metadata`) instead of the JSON mapping. The plugin class is stored in `metadata_plugin_class`. Discovered via `Koha::Plugins->GetPlugins({ method => 'generate_sword_metadata' })`.
- **No `default_packaging` column**: removed in 1.0.2 since there's only one format. The IRI is hardcoded in `Controller.pm` and `Client.pm`.
- **Lazy-loaded packagers**: `Packager.pm` uses `Module::Load` so adding new formats later doesn't require upfront `use` statements.
- **Koha patterns**: uses `Koha::Object`/`Koha::Objects` for DB access, Mojolicious controllers, OpenAPI spec for REST routes, `editcatalogue` permission required.

## API endpoints

All under `/api/v1/contrib/sword/`, require `editcatalogue` permission:

| Method | Path | Description |
|--------|------|-------------|
| GET | `/targets` | List configured targets |
| GET | `/targets/{target_id}/collections` | Fetch collection tree from service document |
| POST | `/biblios/{biblio_id}/publish` | Deposit metadata + files to a collection |

## Metadata mapping

Configured per target as JSON. Keys are MARC tag+subfield, values are DSpace DIM fields:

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

## Build & release

- **Build KPZ**: `npm install && npx gulp build`
- **Version bump**: `npm version patch|minor|major` (updates `package.json` + `SWORDPublisher.pm`, creates git tag)
- **CI**: GitHub Actions runs `prove -v t/` against Koha main/stable/oldstable via KTD
- **Release**: push tag `v*.*.*` to `main` → CI builds KPZ and creates GitHub release

## Testing

```bash
ktd --name sword --shell --run "
  cd /kohadevbox/plugins/sword-publisher &&
  export PERL5LIB=\$PERL5LIB:Koha/Plugin/Com/Theke/SWORDPublisher/lib:. &&
  prove -v t/
"
```

Test DSpace instance: `https://umaza-demo.dspace.theke.io`

## Conventions

- **Commit messages**: `[#N] Description` where N is the GitHub issue number. Multiple issues in one commit are fine: `[#17] Foo [#19] Bar`
- **Issues**: always create a GitHub issue before fixing a bug or adding a feature. Reference it in the commit and CHANGELOG.
- **CHANGELOG**: Keep Changelog format with issue references `(#N)` in each entry. Every released version must have an entry. Never skip versions.
- **Perl style**: `Modern::Perl`, 4-space indent, POD for public methods
- **JS**: jQuery for config page, vanilla JS + Bootstrap 5 Modal API for the publish wizard

## Open issues

- **#5** — Conversion plugins: hook for type-specific metadata converters
- **#8** — Batch publishing via tool interface
- **#17** — Switch metadata to DIM notation (committed, pending push)
- **#18** — Remove default_packaging column (committed, pending push)
- **#19** — Fix duplicate metadata in deposits (committed, pending push)

## Known quirks

- MARC ISBD punctuation (trailing `:`, `;`, `.`, `,`) is stripped from values in `MetadataConverter.pm` via `s/[.,:;\s]+$//`
- Title dedup in `MetadataConverter` seeds `%seen` with the cleaned title to prevent `245a` mapping from duplicating `atom:title`
- `_emit_dim_fields` in METSDSpaceSIP skips `dc.title` and `dc.description.abstract` from `dcterms:field` elements since those are already emitted from atom elements directly
- The `configure.tt` password field shows `********` for saved targets; the Controller detects this sentinel and preserves the existing password on update
