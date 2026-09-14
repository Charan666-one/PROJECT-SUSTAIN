import os
import tempfile

# Isolate the local vector store and disable external calls for the test run.
os.environ.setdefault("VECTOR_STORE_DIR", tempfile.mkdtemp(prefix="vecstore_test_"))
os.environ["ANTHROPIC_API_KEY"] = ""

# Disable login rate limiting for tests (the in-process client shares one IP, so
# the many logins across the suite would otherwise trip the limit).
from app.core.rate_limit import limiter  # noqa: E402
limiter.enabled = False
