import _osx
import os

PIPE = -1
STDOUT = -2
DEVNULL = -3

class SubprocessError(Exception):
    pass

class CalledProcessError(SubprocessError):
    def __init__(self, returncode, cmd, output=None, stderr=None):
        self.returncode = returncode
        self.cmd = cmd
        self.output = output
        self.stderr = stderr
        self.args = (returncode, cmd)
    def __str__(self):
        if self.returncode and self.returncode < 0:
            return "Command '%s' died with signal %d." % (self.cmd, -self.returncode)
        return "Command '%s' returned non-zero exit status %d." % (self.cmd, self.returncode)
    @property
    def stdout(self):
        return self.output

class TimeoutExpired(SubprocessError):
    def __init__(self, cmd, timeout, output=None, stderr=None):
        self.cmd = cmd
        self.timeout = timeout
        self.output = output
        self.stderr = stderr
        self.args = (cmd, timeout)
    def __str__(self):
        return "Command '%s' timed out after %s seconds" % (self.cmd, self.timeout)
    @property
    def stdout(self):
        return self.output

class CompletedProcess:
    def __init__(self, args, returncode, stdout=None, stderr=None):
        self.args = args
        self.returncode = returncode
        self.stdout = stdout
        self.stderr = stderr
    def __repr__(self):
        a = ['args=%r' % (self.args,), 'returncode=%r' % (self.returncode,)]
        if self.stdout is not None:
            a.append('stdout=%r' % (self.stdout,))
        if self.stderr is not None:
            a.append('stderr=%r' % (self.stderr,))
        return "CompletedProcess(%s)" % ', '.join(a)
    def check_returncode(self):
        if self.returncode:
            raise CalledProcessError(self.returncode, self.args, self.stdout, self.stderr)

def _list2cmd(args):
    out = []
    for a in args:
        if not a or any(c in a for c in ' \t\n"\'\\$&|;<>()*?'):
            out.append("'" + a.replace("'", "'\"'\"'") + "'")
        else:
            out.append(a)
    return ' '.join(out)

def list2cmdline(seq):
    return _list2cmd(seq)

def _argv(args, shell):
    if isinstance(args, (str, bytes)):
        if isinstance(args, bytes):
            args = args.decode('utf-8')
        if shell:
            return ['/bin/sh', '-c', args]
        return [args]
    args = [os.fspath(a) for a in args]
    args = [a.decode('utf-8') if isinstance(a, bytes) else a for a in args]
    if shell:
        return ['/bin/sh', '-c', args[0]] + args[1:]
    return args

def _dec(l1, text, encoding, errors):
    b = _mk_bytes(l1)
    if text:
        return b.decode(encoding or 'utf-8', errors or 'strict')
    return b

class Popen:
    def __init__(self, args, bufsize=-1, executable=None, stdin=None, stdout=None, stderr=None,
                 preexec_fn=None, close_fds=True, shell=False, cwd=None, env=None,
                 universal_newlines=None, text=None, encoding=None, errors=None, **kw):
        self.args = args
        self._shell = shell
        self._stdin = stdin
        self._stdout = stdout
        self._stderr = stderr
        self._cwd = os.fspath(cwd) if cwd is not None else None
        self._env = env
        self._text = bool(text or universal_newlines or encoding or errors)
        self._enc = encoding
        self._errs = errors
        self.returncode = None
        self.pid = None
        self.stdin = None
        self.stdout = None
        self.stderr = None
        self._input = None
        self._done = None
        self._started = False
        self._argv = _argv(args, shell)
        if executable:
            self._argv[0] = executable

    def _mode(self):
        m = 0
        if self._stdout == PIPE:
            m |= 1
        elif self._stdout == DEVNULL:
            m |= 16
        elif self._stdout is not None and self._stdout != STDOUT and not isinstance(self._stdout, int):
            m |= 1
        if self._stderr == PIPE:
            m |= 2
        elif self._stderr == STDOUT:
            m |= 4
        elif self._stderr == DEVNULL:
            m |= 32
        elif self._stderr is not None and not isinstance(self._stderr, int):
            m |= 2
        if self._stdin == DEVNULL:
            m |= 8
        return m

    def _run(self, input, timeout):
        if self._done is not None:
            return self._done
        env = None
        if self._env is not None:
            env = ['%s=%s' % (k, v) for k, v in self._env.items()]
        inp = None
        if input is not None:
            if isinstance(input, str):
                input = input.encode('utf-8')
            inp = input._s
        elif self._stdin is not None and self._stdin not in (PIPE, DEVNULL) and not isinstance(self._stdin, int):
            inp = self._stdin.read()
            if isinstance(inp, str):
                inp = inp.encode('utf-8')
            inp = inp._s
        mode = self._mode()
        try:
            rc, out, err, killed = _osx.spawn(self._argv, env, self._cwd, inp, mode, timeout)
        except FileNotFoundError as e:
            if self._cwd is not None and not os.path.isdir(self._cwd):
                raise FileNotFoundError(2, "No such file or directory: %r" % self._cwd)
            raise FileNotFoundError(2, "No such file or directory: %r" % self._argv[0])
        self.pid = 0
        if killed:
            self.returncode = -9
            raise TimeoutExpired(self.args, timeout, _dec(out, self._text, self._enc, self._errs) if mode & 1 else None,
                                 _dec(err, self._text, self._enc, self._errs) if mode & 2 else None)
        self.returncode = rc
        o = _dec(out, self._text, self._enc, self._errs) if (mode & 1) else None
        e = _dec(err, self._text, self._enc, self._errs) if (mode & 2 and not mode & 4) else None
        # redirect to file objects
        if self._stdout is not None and not isinstance(self._stdout, int):
            self._stdout.write(o if self._text else o)
            o = None
        if self._stderr is not None and not isinstance(self._stderr, int):
            self._stderr.write(e)
            e = None
        self._done = (o, e)
        return self._done

    def communicate(self, input=None, timeout=None):
        o, e = self._run(input, timeout)
        return (o, e)

    def wait(self, timeout=None):
        self._run(self._pending_input() if False else None, timeout)
        return self.returncode

    def poll(self):
        if self._done is None:
            self._run(None, None)
        return self.returncode

    def kill(self):
        pass

    def terminate(self):
        pass

    def send_signal(self, sig):
        pass

    def __enter__(self):
        return self

    def __exit__(self, *a):
        if self._done is None:
            self._run(None, None)
        return False

def run(args, *, stdin=None, input=None, stdout=None, stderr=None, capture_output=False, shell=False, cwd=None,
        timeout=None, check=False, encoding=None, errors=None, text=None, env=None, universal_newlines=None, **kw):
    if capture_output:
        if stdout is not None or stderr is not None:
            raise ValueError('stdout and stderr arguments may not be used with capture_output.')
        stdout = PIPE
        stderr = PIPE
    if input is not None:
        if stdin is not None:
            raise ValueError('stdin and input arguments may not both be used.')
    p = Popen(args, stdin=stdin, stdout=stdout, stderr=stderr, shell=shell, cwd=cwd, env=env,
              text=text, universal_newlines=universal_newlines, encoding=encoding, errors=errors)
    try:
        o, e = p.communicate(input, timeout)
    except TimeoutExpired as ex:
        raise
    cp = CompletedProcess(args, p.returncode, o, e)
    if check and p.returncode:
        raise CalledProcessError(p.returncode, args, o, e)
    return cp

def call(args, **kw):
    return run(args, **kw).returncode

def check_call(args, **kw):
    cp = run(args, **kw)
    if cp.returncode:
        raise CalledProcessError(cp.returncode, args)
    return 0

def check_output(args, **kw):
    kw['stdout'] = PIPE
    if 'check' not in kw:
        kw['check'] = True
    return run(args, **kw).stdout

def getstatusoutput(cmd, *, encoding=None, errors=None):
    p = run(cmd, shell=True, stdout=PIPE, stderr=STDOUT, text=True)
    data = p.stdout
    if data[-1:] == '\n':
        data = data[:-1]
    return (p.returncode, data)

def getoutput(cmd, *, encoding=None, errors=None):
    return getstatusoutput(cmd)[1]
