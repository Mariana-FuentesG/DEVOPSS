# Guía de buenas prácticas del repositorio

Esta guía define cómo se trabaja en el repositorio del microservicio **Pagos**: modelo de ramas,
nombres de ramas, mensajes de commit, estructura de carpetas, control de versiones, flujos de
merge y estrategia de revisión. Aplica a todas las personas que contribuyen al proyecto.

## 1. Modelos de ramificación

| Modelo | Cómo funciona | Cuándo conviene | Ventajas en equipos en la nube | Desventajas |
| --- | --- | --- | --- | --- |
| **GitFlow** | Dos ramas permanentes (`main` = producción, `develop` = integración) y ramas temporales `feature/*`, `release/*` y `hotfix/*`. | Productos con versiones planificadas, entregas por hitos y necesidad de corregir producción sin arrastrar trabajo en curso. | Separa claramente lo que está en producción de lo que está en desarrollo; los hotfix se aplican directo sobre `main`; cada versión queda etiquetada. | Más ramas y merges; integra más lento que trunk-based. |
| **GitHub Flow** | Una sola rama principal (`main`) siempre desplegable; cada cambio en una rama corta que vuelve por Pull Request. | Despliegue continuo de aplicaciones web con una sola versión en producción. | Muy simple; revisión obligatoria por PR; ideal con CI/CD automático. | No modela versiones ni releases paralelos. |
| **Trunk-based development** | Todos integran en `trunk`/`main` varias veces al día con ramas muy cortas (horas) y *feature flags*. | Equipos maduros con alta cobertura de pruebas automatizadas y despliegues frecuentes. | Integración continua real, menos conflictos de merge, *feedback* rápido. | Exige pipeline muy confiable y disciplina; código incompleto se esconde con *flags*. |
| **GitLab Flow** | GitHub Flow + ramas de entorno (`staging`, `production`) o de versión. | Cuando el código pasa por varios entornos antes de producción. | Trazabilidad por entorno. | Más ramas que mantener. |

### Modelo elegido: GitFlow

Elegí GitFlow porque este mantiene 2 ramas principales, main donde se encuentra el código estable y listo para producción y develop, donde se integran las nuevas funciones. Al ser un proyecto académico de múltiples etapas, mezclar todo directamente en main aumenta el riesgo de romper lo que ya se encuentra funcionando si la siguiente entrega falla.

Hotfix es una rama de emergencia que sale directo desde el main para corregir fallos críticos durante producción. Primero se utiliza para parchar una versión estable y en consecuencia sincroniza el arreglo con develop evitando subir código incompleto que todavía se encuentra en pruebas para la siguiente entrega.

No elegí trunk-based o GitHub Flow porque no existen las ramas hotfix separadas, ya que solo hay una rama principal, cualquier arreglo que se realice se mezcla junto con el resto del desarrollo.

El primer cambio que se realizó en la documentación entró en la rama develop a través de un Pull Request (evidencias que entraron por el PR #43). Durante ese tiempo el main siguió mostrando la versión estable anterior, la 1.3.2, sin tocarse. Solo cuando todo estuvo revisado y con el pipeline en verde se creó la rama release/1.3.3 y se abrió el siguiente PR #44 hacia main, el cual publicó una nueva versión y disparó el despliegue a AWS. Al mantener main la versión anterior, esta sigue funcionando intacta como respaldo seguro y lista para desplegar, lo que permite trabajar sin verse afectada por pruebas.

## 2. Ramas y convención de nombres

| Rama | Origen | Destino | Propósito | Ejemplo |
| --- | --- | --- | --- | --- |
| `main` | — | — | Código en producción. Solo recibe merges desde `release/*` y `hotfix/*`. Cada merge se etiqueta (`vX.Y.Z`). | `main` |
| `develop` | `main` | — | Rama de integración de la próxima versión. | `develop` |
| `feature/<descripcion>` | `develop` | `develop` | Nueva funcionalidad. | `feature/documentacion-openapi` |
| `release/<version>` | `develop` | `main` y `develop` | Preparar y congelar una versión. | `release/1.0.0` |
| `hotfix/<descripcion>` | `main` | `main` y `develop` | Corrección urgente de producción. | `hotfix/texto-pagina-inicio` |

Reglas de nombres:

- Solo minúsculas, palabras separadas por guiones (`kebab-case`), sin tildes ni espacios.
- Descripción corta y en español que diga **qué** se hace (`feature/pruebas-bdd-cucumber`, no `feature/cambios`).
- Una rama = un objetivo. Se elimina después del merge.

## 3. Mensajes de commit (Conventional Commits)

Formato: `tipo(alcance): descripción en imperativo y minúscula`

| Tipo | Uso | Ejemplo |
| --- | --- | --- |
| `feat` | Nueva funcionalidad | `feat(api): documentar la API con OpenAPI y Swagger UI` |
| `fix` | Corrección de errores | `fix(web): corregir texto de la página de inicio` |
| `test` | Pruebas nuevas o modificadas | `test(bdd): agregar escenarios de comportamiento con Cucumber` |
| `docs` | Solo documentación | `docs: agregar guía de buenas prácticas` |
| `ci` | Pipeline / GitHub Actions | `ci: ejecutar pruebas en cada push a develop` |
| `chore` | Mantenimiento, configuración | `chore: estructura inicial del microservicio` |
| `refactor` | Cambio interno sin cambiar comportamiento | `refactor(service): extraer validación de monto` |

Buenas prácticas: commits pequeños y atómicos, primera línea de máximo 72 caracteres,
cuerpo opcional explicando el **por qué**, y nunca subir secretos (`.env`, tokens, claves).

## 4. Flujos de merge

```mermaid
gitGraph
    commit id: "estructura inicial"
    branch develop
    checkout develop
    branch feature/documentacion-openapi
    commit id: "feat(api)"
    checkout develop
    merge feature/documentacion-openapi
    branch feature/pruebas-bdd-cucumber
    commit id: "test(bdd)"
    checkout develop
    merge feature/pruebas-bdd-cucumber
    branch release/1.0.0
    commit id: "versión 1.0.0"
    checkout main
    merge release/1.0.0 tag: "v1.0.0"
    branch hotfix/texto-pagina-inicio
    commit id: "fix(web)"
    checkout main
    merge hotfix/texto-pagina-inicio tag: "v1.0.1"
    checkout develop
    merge main
```

- **feature → develop:** Pull Request con el pipeline en verde; se usa *merge commit* para conservar la historia de la rama.
- **release → main:** Pull Request que dispara el pipeline (acción configurada para PR a `main`); tras el merge se crea el tag `vX.Y.0`.
- **hotfix → main:** Pull Request directo a `main`, tag `vX.Y.Z+1`, y luego `main` se integra de vuelta en `develop` para no perder la corrección.
- Nunca se hace `push --force` sobre `main` ni `develop`.

## 5. Estrategia de revisión

- Todo cambio entra por **Pull Request**; no se hace push directo a `main`.
- El PR usa la plantilla `.github/pull_request_template.md` (descripción, tipo de cambio y checklist).
- Requisitos para aprobar: pipeline en verde, nombre de rama y commits según esta guía, pruebas y documentación actualizadas.
- Quien revisa deja comentarios en el código; quien abre el PR los resuelve antes del merge.

## 6. Estructura de carpetas

```
DEVOPSS/
├── .github/
│   ├── workflows/ci.yml            # GitHub Actions (CI)
│   └── pull_request_template.md    # plantilla de revisión
├── docs/                           # documentación del proyecto
├── src/
│   ├── main/java/.../pagos/
│   │   ├── controller/             # endpoints REST
│   │   ├── service/                # lógica de negocio
│   │   ├── repository/             # acceso a datos (Spring Data JPA)
│   │   ├── model/                  # entidades
│   │   ├── dto/                    # objetos de entrada/salida
│   │   └── config/                 # configuración (OpenAPI)
│   ├── main/resources/             # application.yml y páginas estáticas
│   └── test/                       # pruebas unitarias y BDD (Cucumber)
├── pom.xml                         # dependencias y build (Maven)
└── README.md
```

## 7. Control de versiones

- **Versionado semántico (SemVer):** `MAYOR.MENOR.PARCHE`.
  - `MAYOR`: cambios incompatibles en la API.
  - `MENOR`: nuevas funcionalidades compatibles (cada `release/*`).
  - `PARCHE`: correcciones (cada `hotfix/*`).
- Cada versión publicada en `main` se marca con un **tag anotado** (`git tag -a v1.0.0 -m "..."`).
- La versión del `pom.xml` se mantiene alineada con el tag.
- `.gitignore` excluye artefactos de compilación (`target/`), configuración de IDE y archivos con secretos.

## 8. Comandos Git del flujo colaborativo

```bash
git clone https://github.com/Mariana-FuentesG/DEVOPSS.git   # obtener el repositorio
git checkout develop && git pull origin develop               # partir desde develop actualizado
git checkout -b feature/mi-cambio                             # crear rama de trabajo
git add . && git commit -m "feat(api): descripción"           # registrar cambios
git push -u origin feature/mi-cambio                          # publicar la rama
# → abrir Pull Request feature/mi-cambio → develop en GitHub, revisar y hacer merge
git checkout develop && git pull                              # traer lo integrado
git branch -d feature/mi-cambio                               # limpiar la rama local
```
