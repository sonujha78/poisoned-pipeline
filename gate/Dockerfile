FROM python:3.13-slim AS tools
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates
WORKDIR /t
RUN set -eu; \
  c=https://github.com/sigstore/cosign/releases/download/v3.1.3; \
  curl -fsSLO $c/cosign-linux-amd64; curl -fsSLO $c/cosign_checksums.txt; \
  grep ' cosign-linux-amd64$' cosign_checksums.txt | sha256sum -c -; \
  g=https://github.com/anchore/grype/releases/download/v0.124.0; \
  curl -fsSLO $g/grype_0.124.0_linux_amd64.tar.gz; curl -fsSLO $g/grype_0.124.0_checksums.txt; \
  sha256sum -c --ignore-missing grype_0.124.0_checksums.txt; \
  tar -xzf grype_0.124.0_linux_amd64.tar.gz grype; \
  mv cosign-linux-amd64 cosign; chmod 755 cosign grype

FROM python:3.13-slim
COPY --from=tools /t/cosign /t/grype /usr/local/bin/
WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir --require-hashes -r requirements.txt \
  && mkdir /cache && chown 10001 /cache
COPY main.py policy.py ./
ENV HOME=/tmp GRYPE_DB_CACHE_DIR=/cache
USER 10001
CMD ["uvicorn", "main:app", "--host", "127.0.0.1", "--port", "8200"]
