# CI-CD01

![CI](https://github.com/pedrorubacow/CI-CD01/actions/workflows/ci.yml/badge.svg)

API Flask simples usada como veículo para um pipeline de CI/CD de ponta a ponta no GitHub Actions: lint, testes, build de imagem, segurança da cadeia de suprimentos (SBOM, scan de CVEs e assinatura) e deploy automático numa VM EC2 com smoke test.

A aplicação é propositalmente pequena. O foco do projeto é o caminho que o código percorre do commit até produção.

## Fluxo do pipeline

```mermaid
flowchart LR
    PR[Pull request] --> B
    M[Merge na main] --> B
    B["build<br/>ruff + pytest"] --> D["docker<br/>hadolint + build<br/>SBOM + Trivy"]
    D -->|só na main| P["publish<br/>push no GHCR<br/>+ assinatura cosign"]
    P --> DP["deploy<br/>SSH na EC2<br/>+ smoke test"]
```

Em pull request rodam só `build` e `docker`. `publish` e `deploy` rodam apenas em push na `main`.

## Etapas e por que cada uma existe

| Job | O que faz | Por que existe |
| --- | --- | --- |
| `build` | `ruff check` e `pytest` | Código com erro de estilo ou teste quebrado não segue adiante. |
| `docker` | `hadolint`, `docker build`, SBOM (Syft, CycloneDX) e scan (Trivy) | Barra Dockerfile ruim e CVE crítica com correção disponível **antes do merge** (shift left). O SBOM fica como artefato do run. |
| `publish` | Push para o GHCR com tag `sha-<commit>` e assinatura keyless com cosign | Gera um artefato rastreável até o commit e prova que ele saiu deste pipeline. Roda só na `main`, para que um PR de terceiros nunca publique imagem. |
| `deploy` | SSH na EC2, `docker pull` pelo digest, troca do container e smoke test em `/version` | Coloca no ar exatamente a imagem assinada e confirma que a versão nova respondeu, não só que algo respondeu. |

## Decisões de segurança

- **Menor privilégio:** `packages: write` e `id-token: write` só no job `publish`. Os secrets da VM ficam num environment `production` restrito à `main`.
- **Actions sensíveis fixadas por hash de commit** (Trivy, ssh-action), porque tags podem ser movidas, como aconteceu com a `trivy-action` em março de 2026.
- **Imagem multi-stage com usuário não-root** e servidor gunicorn.
- **Deploy e assinatura pelo digest** (`@sha256:...`), não pela tag.
- **Build único (build once, promote):** a imagem é construída uma vez no job `docker`, passa pelo SBOM e pelo scan e é repassada como artefato ao `publish`, que publica e assina exatamente essa imagem.

## Como rodar localmente

Com Python:
```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
python app.py
```

Com Docker:
```bash
docker build -t ci-cd01 .
docker run --rm -p 5000:5000 ci-cd01
```

Ou direto da imagem publicada:
```bash
docker pull ghcr.io/pedrorubacow/ci-cd01:sha-<commit>
```

## Endpoints

| Rota | Resposta |
| --- | --- |
| `GET /health` | `{"status": "ok"}` |
| `GET /version` | `{"version": "<valor de APP_VERSION>"}`, ou `dev` quando a variável não existe. No deploy, recebe o SHA do commit. |

## Testes

```bash
ruff check .
pytest -v
```

## Verificar a assinatura de uma imagem

```bash
cosign verify ghcr.io/pedrorubacow/ci-cd01:sha-<commit> \
  --certificate-identity-regexp '^https://github.com/pedrorubacow/CI-CD01/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Monitoramento

Prometheus, blackbox exporter e Grafana sobem localmente com `docker compose up -d --build` dentro de `monitoring/`. O blackbox testa o `/health` a cada 15 segundos, e a regra `ApiFora` dispara quando a API fica fora por mais de 30 segundos.

Alerta disparando com a API parada:

![Alerta ApiFora em Firing no Prometheus](docs/img/alerta-firing.png)

Queda e retorno da API no Grafana. O pico de latência é o probe esperando o timeout antes de marcar a falha:

![Dashboard do Grafana com disponibilidade e tempo de resposta](docs/img/grafana-dashboard.png)

## Problemas reais que apareceram

- **Container subia, mas não respondia:** o Flask escutava em `127.0.0.1`, o localhost do próprio container. Passei a escutar em `0.0.0.0` e removi o `debug=True`, que nesse endereço permitiria executar código no servidor.
- **Imagem grande:** o `COPY . .` levava `.venv`, `.git` e testes para a imagem. Com `.dockerignore` ela caiu de 282 MB para 200 MB, e com o build multi-stage copiando só os pacotes instalados, para 185 MB.
- **Usuário não-root sumindo:** o `useradd` estava no estágio builder, que é descartado no multi-stage. Movi para o estágio final; o hadolint apontou um `RUN` que tinha ficado esquecido (DL3059).
- **CI falhou no lint, mas passava na minha máquina:** imports fora de ordem (I001) que eu não tinha checado antes do push. Corrigi com `ruff check --fix .` e passei a rodar o ruff antes de todo push.
- **Validar que o scan barra de verdade:** adicionei `Django==3.2.0` de propósito. O job `docker` falhou com 6 CVEs críticas e voltou a passar depois do revert.
- **Tags da `trivy-action` comprometidas (março de 2026):** como tag de action pode ser movida, fixei as actions sensíveis pelo hash do commit.

## O que eu faria diferente em produção

- **Sem porta 22 aberta:** trocar SSH por AWS Systems Manager com autenticação OIDC.
- **HTTPS** com Nginx ou Load Balancer na frente do container.
- **`cosign verify` no servidor** antes de rodar a imagem.
- **State remoto do Terraform:** levar o state para um bucket S3 com lock, para trabalhar de mais de um PC ou em equipe.

## Status

- [x] Fase 0 — repositório e regras
- [x] Fase 1 — API com testes
- [x] Fase 2 — CI no GitHub Actions
- [x] Fase 3 — Dockerfile multi-stage e hadolint
- [x] Fase 4 — publicação no GHCR
- [x] Fase 5 — SBOM, scan e assinatura
- [x] Fase 6 — deploy na EC2
- [x] Fase 7 — documentação
- [x] Fase 8 — Terraform
- [x] Fase 9 — monitoramento
