FROM rocker/r-ver:4.4.1

WORKDIR /app

COPY install_packages.R /app/install_packages.R
RUN apt-get update && apt-get install -y \
    libxml2-dev \
    libcurl4-openssl-dev \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*
RUN Rscript /app/install_packages.R

COPY . /app

EXPOSE 8000

ENV PORT=8000
ENV CORS_ORIGIN=*
ENV RATE_LIMIT_REQUESTS=60
ENV RATE_LIMIT_WINDOW_SEC=60

CMD ["Rscript", "run_api.R"]
