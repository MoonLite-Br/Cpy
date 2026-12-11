S_IFMT_MASK = 0o170000
S_IFDIR = 0o040000
S_IFCHR = 0o020000
S_IFBLK = 0o060000
S_IFREG = 0o100000
S_IFIFO = 0o010000
S_IFLNK = 0o120000
S_IFSOCK = 0o140000
S_ISUID = 0o4000
S_ISGID = 0o2000
S_ISVTX = 0o1000
S_IRWXU = 0o700
S_IRUSR = 0o400
S_IWUSR = 0o200
S_IXUSR = 0o100
S_IRWXG = 0o070
S_IRGRP = 0o040
S_IWGRP = 0o020
S_IXGRP = 0o010
S_IRWXO = 0o007
S_IROTH = 0o004
S_IWOTH = 0o002
S_IXOTH = 0o001
ST_MODE = 0
ST_INO = 1
ST_DEV = 2
ST_NLINK = 3
ST_UID = 4
ST_GID = 5
ST_SIZE = 6
ST_ATIME = 7
ST_MTIME = 8
ST_CTIME = 9

def S_IMODE(mode):
    return mode & 0o7777

def S_IFMT(mode):
    return mode & 0o170000

def S_ISDIR(m): return (m & 0o170000) == 0o040000
def S_ISCHR(m): return (m & 0o170000) == 0o020000
def S_ISBLK(m): return (m & 0o170000) == 0o060000
def S_ISREG(m): return (m & 0o170000) == 0o100000
def S_ISFIFO(m): return (m & 0o170000) == 0o010000
def S_ISLNK(m): return (m & 0o170000) == 0o120000
def S_ISSOCK(m): return (m & 0o170000) == 0o140000

def filemode(mode):
    kind = {0o040000: 'd', 0o020000: 'c', 0o060000: 'b', 0o100000: '-', 0o010000: 'p', 0o120000: 'l', 0o140000: 's'}.get(mode & 0o170000, '?')
    perms = ''
    for who in (6, 3, 0):
        bits = (mode >> who) & 7
        perms += 'r' if bits & 4 else '-'
        perms += 'w' if bits & 2 else '-'
        perms += 'x' if bits & 1 else '-'
    return kind + perms
