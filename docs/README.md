# Edify documentation site

The source of [docs.edifyapp.org](https://docs.edifyapp.org): a [Jekyll](https://jekyllrb.com/) site using the
[just-the-docs](https://just-the-docs.com/) theme, written for ward leaders. Developer docs live in `dev/`, not here.

## Previewing locally

```bash
cd docs
bundle install
bundle exec jekyll serve
```

The site is at http://localhost:4000 and rebuilds as you save.

## Adding a page

Write Markdown in a section folder. Each section has an `index.md` with `has_children: true`; each page in it gives
`title`, `parent` (the section's title) and `nav_order` in its front matter:

```markdown
---
title: Importing members
parent: Getting started
nav_order: 2
---
```

Screenshots use sample data, never real member names.

## Deploying

`.github/workflows/deploy-docs.yml` builds the site and publishes it to GitHub Pages on every push to master that
touches `docs/`; it can also be run by hand from the Actions tab. The custom domain is set in the repository's Pages
settings, with a DNS-only CNAME from `docs.edifyapp.org` to `edifyapporg.github.io` in Cloudflare.

The theme's colors are in `_sass/color_schemes/edify.scss`.
