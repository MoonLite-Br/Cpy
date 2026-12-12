# cpm.resolver - backtracking dependency resolver (highest-first, lock-preferring)
from cpm import semver, manifest
from cpm.errors import ResolveError
from cpm import providers as P

CPY_VERSION = '1.13.0'

class Resolver:
    def __init__(self, registries, cache=None, locked=None, project='.', cpy_version=CPY_VERSION, update=()):
        self.regs = registries          # list of StaticRegistry
        self.gh = P.GitHub(cache)
        self.url = P.UrlProvider(cache)
        self.path = P.PathProvider(project)
        self.locked = dict(locked or {})
        for n in update:                # names to ignore in lock (to upgrade)
            self.locked.pop(n, None)
        self.cpy_version = cpy_version
        self._cands = {}
        self.steps = 0

    # ---- candidate discovery -------------------------------------------
    def _pinned_dep(self, cons):
        for dep, who in cons:
            if dep.kind != 'range' and not (dep.kind == 'github' and dep.range is not None):
                return dep
        return None

    def _provider_cands(self, name, cons):
        pin = self._pinned_dep(cons)
        if pin is not None:
            key = (name, pin.spec)
            if key not in self._cands:
                if pin.kind == 'github':
                    self._cands[key] = self.gh.candidates(pin)
                elif pin.kind == 'url':
                    self._cands[key] = self.url.candidates(pin)
                else:
                    self._cands[key] = self.path.candidates(pin)
            return self._cands[key]
        gh = [d for d, w in cons if d.kind == 'github']
        if gh:
            key = (name, 'gh:' + gh[0].spec)
            if key not in self._cands:
                self._cands[key] = self.gh.candidates(gh[0])
            return self._cands[key]
        key = (name, 'reg')
        if key not in self._cands:
            found = []
            for r in self.regs:
                found = r.candidates(name)
                if found:
                    break
            self._cands[key] = found
        return self._cands[key]

    def _cpy_ok(self, c):
        if not c.cpy:
            return True
        try:
            return semver.satisfies(self.cpy_version, c.cpy, True)
        except Exception:
            return True

    def _ordered(self, name, cons):
        cands = self._provider_cands(name, cons)
        ok = []
        for c in cands:
            if all(d.accepts(c.version) for d, w in cons):
                ok.append(c)
        locked_v = self.locked.get(name)
        def key(c):
            v = semver.Version.parse(c.version)
            return (1 if c.version == locked_v else 0, 0 if c.yanked else 1, 0 if v.is_prerelease else 1, v.key())
        ok.sort(key=key, reverse=True)
        out = []
        for c in ok:
            if c.yanked and c.version != locked_v:
                continue
            out.append(c)
        return out, cands

    # ---- search ---------------------------------------------------------------
    def resolve(self, root_deps):
        """root_deps: name -> Dep.  Returns name -> Candidate."""
        cons = {}
        for n, d in root_deps.items():
            cons[n] = [(d, '<root>')]
        self.err = None
        res = self._solve(dict(cons), {}, list(root_deps))
        if res is None:
            raise ResolveError(self.err or "no solution")
        return res

    def _fail(self, msg):
        if self.err is None or len(msg) >= 0:
            self.err = msg

    def _explain(self, name, cons, cands):
        lines = []
        who = ", ".join("%s wants %s" % (w, d.spec) for d, w in cons)
        if not cands:
            if any(d.kind == 'range' for d, w in cons):
                lines.append("package %r not found in any registry (%s)" % (name, ", ".join(r.base for r in self.regs) or "none configured"))
            else:
                lines.append("package %r: no versions found" % name)
            lines.append("  required by: " + who)
        else:
            vs = ", ".join(c.version for c in sorted(cands, key=lambda c: semver.Version.parse(c.version).key()))
            lines.append("no version of %r satisfies all constraints" % name)
            lines.append("  required by: " + who)
            lines.append("  available:   " + vs)
        return "\n".join(lines)

    def _solve(self, cons, chosen, todo):
        self.steps += 1
        if self.steps > 20000:
            raise ResolveError("resolver gave up after too many steps (conflicting constraints)")
        # pick next unresolved name
        name = None
        for n in todo:
            if n not in chosen:
                name = n
                break
        if name is None:
            return chosen
        ordered, allc = self._ordered(name, cons[name])
        if not ordered:
            self._fail(self._explain(name, cons[name], allc))
            return None
        skipped_cpy = []
        for c in ordered:
            if not self._cpy_ok(c):
                skipped_cpy.append(c)
                continue
            new_cons = {k: list(v) for k, v in cons.items()}
            ok = True
            new_todo = list(todo)
            for dn, spec in sorted(c.deps.items()):
                dep = manifest.parse_dep(dn, spec)
                if dep.kind == 'path':
                    raise ResolveError("%s@%s: 'path:' dependencies are only allowed in the root project" % (name, c.version))
                new_cons.setdefault(dn, []).append((dep, '%s@%s' % (name, c.version)))
                if dn in chosen:
                    if not dep.accepts(chosen[dn].version):
                        self._fail("conflict on %r: %s@%s needs %s but %s is already selected" % (
                            dn, name, c.version, dep.spec, chosen[dn].version))
                        ok = False
                        break
                elif dn not in new_todo:
                    new_todo.append(dn)
            if not ok:
                continue
            nc = dict(chosen)
            nc[name] = c
            r = self._solve(new_cons, nc, new_todo)
            if r is not None:
                return r
        if skipped_cpy and len(skipped_cpy) == len(ordered):
            self._fail("%s requires a different cpy version (this is %s): %s" % (
                name, self.cpy_version, ", ".join("%s needs cpy %s" % (c.version, c.cpy) for c in skipped_cpy)))
        return None
