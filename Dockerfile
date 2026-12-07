FROM python:3.14-slim AS base

# Prevent .pyc writes on read-only filesystems and flush logs immediately.
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Install dependencies before copying source to maximize layer cache hits.
COPY requirements.txt .
RUN pip install --no-cache-dir --disable-pip-version-check --root-user-action=ignore -r requirements.txt

COPY helloapp/ helloapp/

# Runs the unit test suite against the exact runtime layers.
FROM base AS test
RUN python -m unittest -v helloapp.test

FROM base AS runtime

# Numeric UID/GID lets Kubernetes enforce runAsNonRoot without passwd lookups.
USER 65532:65532

EXPOSE 8080

# Exec form ensures Gunicorn receives SIGTERM directly.
# /dev/shm heartbeat storage and disabled control socket allow a read-only rootfs.
CMD ["gunicorn", "--bind=0.0.0.0:8080", "--workers=2", "--worker-tmp-dir=/dev/shm", "--no-control-socket", "--access-logfile=-", "helloapp.app:app"]
