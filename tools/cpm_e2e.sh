#!/bin/sh
# end-to-end test of cpm against a local static registry. usage: sh tools/cpm_e2e.sh
R=$(cd "$(dirname "$0")/.." && pwd)
CPM=$R/tools/cpm; CPY=$R/bin/cpy
S=$(mktemp -d /tmp/cpme2eXXXXXX)
export CPI_HOME=$S/home
unset CPI_REGISTRY
mkpkg(){
  d=$S/src/$1-$2; mkdir -p $d/src $d/bin
  echo "{\"name\":\"$1\",\"version\":\"$2\",\"description\":\"pkg $1\",\"src\":\"src\",\"dependencies\":$3,\"bin\":{\"$1-hi\":\"bin/hi.cpi\"}}" > $d/cpi.json
  printf "VERSION='$2'\ndef hello(n): return 'hello $1 $2 ' + n\n" > $d/src/$1.cpi
  printf "import $1\nprint($1.hello('cli'))\n" > $d/bin/hi.cpi
  (cd $d && $CPM publish --registry $S/reg >/dev/null) || echo "PUBLISH FAIL $1 $2"
}
mkpkg greet 1.0.0 '{}'; mkpkg greet 1.1.0 '{}'; mkpkg greet 2.0.0 '{}'
mkpkg fmt 1.0.0 '{"greet":"^1.0.0"}'
mkpkg old 1.0.0 '{"greet":"^2.0.0"}'
mkdir $S/app && cd $S/app
$CPM init --name app; $CPM registry add $S/reg
echo "--- add fmt"; $CPM add fmt
grep -A3 dependencies cpi.json
printf "import fmt, greet\nprint(fmt.hello('x'), greet.hello('y'))\n" > main.cpi
$CPY main.cpi
echo "--- tree"; $CPM tree
echo "--- why greet"; $CPM why greet
echo "--- outdated"; $CPM outdated
echo "--- bin"; cpi_modules/bin/greet-hi
echo "--- frozen reinstall"; rm -rf cpi_modules; $CPM install --frozen; $CPY main.cpi
echo "--- conflict (old needs greet ^2, fmt needs ^1)"; $CPM add old; echo "rc=$?"
echo "--- remove fmt"; $CPM remove fmt; $CPM list
echo "--- update greet to 2"; $CPM add greet@^2; $CPM list
echo "--- search"; $CPM search gre
echo "--- yank greet 2.0.0, add old fails?"; (cd $S/src/greet-2.0.0 && $CPM yank greet@2.0.0 --registry $S/reg); $CPM install; $CPM list
echo "--- sha tamper"; $CPM cache clean >/dev/null; printf 'x' >> $S/reg/packages/greet/greet-1.1.0.tar.gz; rm -rf cpi_modules cpi.lock; $CPM add greet@1.1.0; echo "rc=$?"
echo "--- path dep"; mkdir -p $S/loc/src $S/app2; printf '{"name":"loc","version":"0.0.1","src":"src","dependencies":{}}' > $S/loc/cpi.json; echo "X=7" > $S/loc/src/loc.cpi
cd $S/app2; $CPM init --name app2 >/dev/null; $CPM registry add $S/reg >/dev/null
$CPM add loc@path:../loc; printf "import loc\nprint(loc.X)\n" > p.cpi; $CPY p.cpi; grep -c path+ cpi.lock
echo "--- scripts"; printf '{"name":"app2","version":"0.1.0","scripts":{"hi":"echo script-ok"},"dependencies":{"loc":"path:../loc"}}' > cpi.json; $CPM run hi
echo "--- github spec parse only (no network)"; $CPY -c "from cpm import manifest; d=manifest.parse_dep('x','github:a/b#v1'); print(d.owner,d.repo,d.ref)"
echo "--- pack determinism"; cd $S/src/greet-1.0.0; $CPM pack --out $S/o1 | tail -1; $CPM pack --out $S/o2 | tail -1
echo "DONE $S"

