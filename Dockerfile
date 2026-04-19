FROM rocker/r-ver:4.4.1

# ── System dependencies ───────────────────────────────────────────────────────
RUN apt-get update && apt-get install -y --no-install-recommends \
    libxml2-dev \
    libcurl4-openssl-dev \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# ── Install R packages (cached layer) ────────────────────────────────────────
COPY install_packages.R /app/install_packages.R
RUN Rscript /app/install_packages.R

# ── Copy application source ───────────────────────────────────────────────────
COPY api.R run_api.R utils.R train_model.R preprocess.R scraper.R /app/

# ── Create persistent directories ─────────────────────────────────────────────
# Mount these as Docker volumes to survive container restarts:
#   docker run -v ./dataset:/app/dataset -v ./data:/app/data -v ./logs:/app/logs ...
RUN mkdir -p /app/dataset /app/data /app/logs

# ── Environment defaults ───────────────────────────────────────────────────────
ENV PORT=8000
ENV CORS_ORIGIN=*
ENV RATE_LIMIT_REQUESTS=60
ENV RATE_LIMIT_WINDOW_SEC=60

EXPOSE 8000

# Health check so Docker knows when the API is actually ready
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

CMD ["Rscript", "/app/run_api.R"]
