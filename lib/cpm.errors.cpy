class CpmError(Exception):
    """Base class for every error cpm raises on purpose."""
    exit_code = 1

class ManifestError(CpmError):
    pass

class FetchError(CpmError):
    pass

class IntegrityError(CpmError):
    pass

class ResolveError(CpmError):
    pass

class InstallError(CpmError):
    pass
