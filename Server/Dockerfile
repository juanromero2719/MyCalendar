# Imagen de compilación (contexto = raíz del repo, para incluir Packages/ y migrations/)
FROM swift:6.4-noble AS build
WORKDIR /build
COPY Packages ./Packages
COPY Server/Package.swift ./Server/
RUN cd Server && swift package resolve
COPY Server ./Server
RUN cd Server && swift build -c release --static-swift-stdlib \
    && mkdir -p /staging && cp "$(swift build -c release --show-bin-path)/Server" /staging/

# Imagen final mínima
FROM ubuntu:noble
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --create-home app
WORKDIR /app
COPY --from=build /staging/Server ./Server
COPY migrations ./migrations
USER app
ENV MIGRATIONS_DIR=/app/migrations PORT=8080
EXPOSE 8080
ENTRYPOINT ["./Server"]
