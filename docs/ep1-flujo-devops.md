# EP1 — Flujo de trabajo DevOps con Git, GitHub y GitHub Actions

Documento de la Evaluación Parcial 1 (DOY0101). Resume cómo se aplicó GitFlow sobre el
microservicio **Pagos**, la trazabilidad de cada cambio y el rol de GitHub Actions en el proceso CI/CD.

## 1. Mapa de la pauta

| Apartado / IE | Evidencia en el repositorio |
| --- | --- |
| Ramas `main`, `develop`, `feature/*`, `hotfix/*` (IE5) | [Ramas del repositorio](https://github.com/Mariana-FuentesG/DEVOPSS/branches/all) |
| GitFlow justificado (IE1) | [Guía, sección 1](guia-buenas-practicas.md#1-modelos-de-ramificación) |
| 2+ features y 1 hotfix por Pull Request (IE2) | Tabla de trazabilidad (sección 2) |
| Convenciones de commits, merge, ramas y revisión (IE5) | [docs/guia-buenas-practicas.md](guia-buenas-practicas.md) y [plantilla de PR](../.github/pull_request_template.md) |
| Acción de GitHub Actions en push a `develop` y PR a `main` (IE3/IE4) | [.github/workflows/ci.yml](../.github/workflows/ci.yml) y sección 3 |

## 2. Trazabilidad del código (IE2)

Cada cambio nace en una rama con nombre según la guía, se registra con un commit
Conventional Commits, se publica con `git push`, entra por Pull Request y queda verificado por
GitHub Actions. La historia completa se ve con `git log --oneline --graph --all`.

| # | Rama | Tipo | Destino | Commit principal | Verificación CI |
| --- | --- | --- | --- | --- | --- |
| [PR #1](https://github.com/Mariana-FuentesG/DEVOPSS/pull/1) | `feature/documentacion-openapi` | feature | `develop` | `feat(api): documentar la API con OpenAPI y Swagger UI` | [push a develop](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46173604852) ✅ |
| [PR #2](https://github.com/Mariana-FuentesG/DEVOPSS/pull/2) | `feature/pruebas-bdd-cucumber` | feature | `develop` | `test(bdd): agregar escenarios de comportamiento con Cucumber` | [push a develop](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46173726018) ✅ |
| [PR #3](https://github.com/Mariana-FuentesG/DEVOPSS/pull/3) | `feature/guia-buenas-practicas` | feature (docs) | `develop` | `docs: agregar guía de buenas prácticas y plantilla de PR` | [push a develop](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46173876358) ✅ |
| [PR #4](https://github.com/Mariana-FuentesG/DEVOPSS/pull/4) | `release/1.0.0` | release | `main` | `chore(release): preparar versión 1.0.0` | [PR a main](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46173950567) ✅ |
| [PR #5](https://github.com/Mariana-FuentesG/DEVOPSS/pull/5) | `hotfix/texto-pagina-inicio` | hotfix | `main` | `fix(web): corregir texto y estructura de la página de inicio` | [PR a main](https://github.com/Mariana-FuentesG/DEVOPSS/actions/runs/46174074688) ✅ |
| [PR #6](https://github.com/Mariana-FuentesG/DEVOPSS/pull/6) | `main` | back-merge | `develop` | integra release 1.0.0 y hotfix 1.0.1 en `develop` | push a develop ✅ |

Comandos usados en el flujo (ejemplo real con la feature del PR #2):

```bash
git clone https://github.com/Mariana-FuentesG/DEVOPSS.git && cd DEVOPSS
git checkout develop && git pull origin develop
git checkout -b feature/pruebas-bdd-cucumber
git add pom.xml src/test README.md
git commit -m "test(bdd): agregar escenarios de comportamiento con Cucumber"
git push -u origin feature/pruebas-bdd-cucumber
# Pull Request feature/pruebas-bdd-cucumber → develop, revisión y merge
git checkout develop && git pull
```

Hotfix (PR #5): la rama sale de `main`, vuelve a `main` por PR (versión 1.0.1) y después
`main` se integra en `develop` (PR #6) para que la corrección no se pierda en la próxima versión.

## 3. GitHub Actions y su rol en CI/CD (IE3 / IE4)

El workflow [`ci.yml`](../.github/workflows/ci.yml) se ejecuta en runners de GitHub
(máquinas virtuales Ubuntu en la nube), que actúan como **entorno cloud simulado** de integración:

| Evento | Por qué |
| --- | --- |
| `push` a `develop` | Cada feature integrada se compila y prueba de inmediato: si algo se rompe, se detecta en minutos (integración continua). |
| `pull_request` a `main` | Ninguna release ni hotfix llega a producción sin que el pipeline esté en verde. |
| `workflow_dispatch` | Permite relanzar el pipeline manualmente. |

Pasos del job `build-test`: descarga del código → Java 25 con caché de Maven → `mvn -B verify`
(compilación + pruebas JUnit, MockMvc y Cucumber) → publicación de los reportes de Surefire
como artefacto. Si una prueba falla, el job queda en rojo y el PR lo muestra antes del merge.

Este workflow es la base que se ampliará en la EP2 (contenedores, seguridad y despliegue) y en
la EP3 (observabilidad y cumplimiento).

## 4. Uso de inteligencia artificial

Se utilizó *Claude Opus 5.5* (Anthropic, 2026) como apoyo para estructurar el repositorio,
redactar la guía de buenas prácticas y la documentación técnica, y automatizar los Pull Requests.
El contenido fue revisado y validado por la autora. La justificación del modelo de ramas, las
conclusiones y la reflexión personal fueron escritas sin IA, según la pauta.

- Anthropic. (2026). *Claude Opus 5.5* (versión de noviembre) [Modelo Grande de Lenguaje]. <https://claude.ai/>
- Bibliotecas Duoc UC. (2025). *Uso ético de la inteligencia artificial: cita y referencia en APA*. <https://bibliotecas.duoc.cl/ia>

## 5. Conclusiones y reflexión personal

Anteriormente no utilizaba mucho GitHub debido a que no lo manejaba en profundidad, y cuando lo hacía solía subir los cambios de forma básica sin una estructura clara. Gracias a este ramo aprendí a sacarle el máximo provecho trabajando de manera ordenada mediante ramas protegidas (`develop` y `main`), Pull Requests y el versionado semántico (`1.0.0` a `1.3.3`). También aprendí a utilizar herramientas clave como GitHub Actions, entendiendo cómo el pipeline compila y valida automáticamente cada cambio antes de permitir su integración. Un momento concreto que me ayudó a comprender este flujo fue ver las ejecuciones en la pestaña Actions y aplicar un hotfix (como en el PR #5) para corregir un fallo sin afectar el desarrollo en curso.

En cuanto a mi contribución en el proyecto, definí trabajar bajo la estrategia GitFlow, seleccioné el microservicio, revisé los Pull Requests junto con la guía de buenas prácticas y utilicé la IA como herramienta de apoyo para aprender más rápido, validando siempre por mi cuenta cada configuración y resultado. Todo este aprendizaje sobre control de versiones y automatización me servirá directamente para el ramo de DevOps que cursaré el próximo semestre, permitiéndome enfrentarlo con una base sólida y sin que se me dificulte tanto.
