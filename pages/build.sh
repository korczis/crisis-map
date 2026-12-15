#!/bin/sh
# The published site, built the way CI deploys it:
#   1. the pages, from the capability registry and the catalog (mix crisis_map.site);
#   2. the stylesheet (Tailwind v4 + Flowbite 4, src/site.css) and the self-hosted scripts
#      (Flowbite, Alpine, Swagger UI and src/*.js), never a CDN;
#   3. the site-kit SEO step (canonical, OpenGraph cards, JSON-LD, sitemap.xml, robots.txt,
#      llms.txt) and the site-kit gate (links, fragments, orphans and every SEO file), which
#      exits 1 listing every finding.
#
#   sh pages/build.sh [out]        # default: site/ at the repository root (gitignored)
#   COMMIT=<sha> sh pages/build.sh  # stamps the OpenGraph cards with the commit
#
# Needs `yarn install --frozen-lockfile` in pages/ first, Elixir for step 1 and Node >= 24.2.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
out=${1:-$root/site}
case $out in
  /*) ;;
  *) out="$PWD/$out" ;;
esac

# A previous build is replaced; any other non-empty directory is refused, never emptied.
if [ -d "$out" ] && [ -n "$(ls -A "$out")" ]; then
  if [ -f "$out/sitemap.xml" ] && [ -f "$out/assets/site.css" ]; then
    rm -rf "$out"
  else
    echo "build.sh: $out is not empty and holds no previous build; remove it first" >&2
    exit 2
  fi
fi

(cd "$root" && MIX_ENV="${MIX_ENV:-dev}" mix crisis_map.site --out "$out")

# Node from pages/.tool-versions from here on.
cd "$here"
nm="$here/node_modules"
mkdir -p "$out/assets/swagger-ui"
"$nm/.bin/tailwindcss" -i "$here/src/site.css" -o "$out/assets/site.css" --minify
cp "$nm/flowbite/dist/flowbite.min.js" "$out/assets/flowbite.min.js"
cp "$nm/alpinejs/dist/module.esm.min.js" "$out/assets/alpine.esm.js"
cp "$here/src/app.js" "$here/src/theme.mjs" "$here/src/swagger.js" "$out/assets/"
for f in swagger-ui-bundle.js swagger-ui.css LICENSE NOTICE; do
  cp "$nm/swagger-ui-dist/$f" "$out/assets/swagger-ui/$f"
done

node site-kit/seo.mjs "$out" --config site-kit.json ${COMMIT:+--commit "$COMMIT"}
node site-kit/links.mjs "$out" --config site-kit.json
