FROM rust:1.91 AS build
WORKDIR /app
COPY . .
RUN cargo build --release
FROM debian:trixie-slim
COPY --from=build /app/target/release/arcade /arcade
CMD ["/arcade"]
