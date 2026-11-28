# Changelog

Formato basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y versionado semántico.

## [1.1.0] - 2026-11-28

### Agregado
- Documento de la EP1 con trazabilidad de Pull Requests y rol de GitHub Actions (PR #7).

## [1.0.1] - 2026-11-28

### Corregido
- Texto duplicado y con errores en la página de inicio (`index.html`).
- Pie de página ubicado fuera de `<body>` (HTML inválido).

## [1.0.0] - 2026-11-28

### Agregado
- API REST de pagos (CRUD) con Spring Boot, Spring Data JPA y H2.
- Documentación OpenAPI con Swagger UI y Redoc (PR #1).
- Pruebas de comportamiento BDD con Cucumber (PR #2).
- Guía de buenas prácticas del repositorio y plantilla de Pull Request (PR #3).
- Acción de GitHub Actions que compila y prueba en cada push a `develop` y PR a `main`.
