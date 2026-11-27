# Project Lifecycle Tracker (Steps 1–18 — L1 / L2 Guide)

This page tracks our **18-step build process** in plain English so everyone on
the L1/L2 team can see what we have already built, what is being tested, and
what is still needed before going to Production.

For technical details on the OpenStack host (`192.168.88.14`), see
[How Our Private Cloud Is Built](openstack-build.md) and
[Environment Discovery](discovery.md).

| Step | Stage | Status | What This Means in Plain English |
| --- | --- | --- | --- |
| **1** | **IDEA** | Done | Build a private cloud on OpenStack for running containerized apps, managed by an AI assistant with strict safety rules. |
| **2** | **RESEARCH** | Done | Checked our existing OpenStack server (`192.168.88.14`), `k8s-apps` cluster, local `Ollama` AI models, and Terraform/Python repo. |
| **3** | **DEFINE THE USER** | Done | Defined 4 user roles: **Platform Admin** (builds cloud), **App Engineer** (deploys apps), **AI Assistant** (helps diagnose & asks before changing anything), and **Security/QA Reviewer**. |
| **4** | **PRD** | Done | Listed what the system must do: safe OpenStack onboarding, Kubernetes storage (`cinder-csi`), AI chat/voice console with human approval tokens, and monitoring. |
| **5** | **CHOOSE TECH STACK** | Done | **IaC**: Terraform `1.14.3` + Python `3.13` • **Cloud**: OpenStack + Magnum (`CAPI/CAPO v0.15.2 + ORC`) + Kubernetes `v1.33.12` • **AI**: FastAPI + OPA + PostgreSQL + `Ollama` (`llama3.2:3b`) • **UI**: React (`dc-console`). |
| **6** | **ARCHITECTURE** | Done | Users connect via `192.168.88.14` → `k8s-apps` (`172.29.100.125`) → `dc-console` / `dc-core-api` → `OPA` policy check → host `Ollama` (`172.29.100.1:11434`). |
| **7** | **DESIGN** | Done | Separated Terraform roots/modules, added non-root container rules, `cinder-csi` storage, and single-use confirmation tokens for AI actions. |
| **8** | **PROJECT RULES** | Done | Written in [AGENTS.md](../AGENTS.md): one phase at a time, check facts before changing anything, never put passwords in Git, and always get human approval before risky/prod changes. |
| **9** | **TASK BREAKDOWN** | Done | Split the remaining work into Steps 10–18 below (and detailed phases in [phases.md](phases.md)). |
| **10** | **SETUP** | Done | Verified all local tools (`Terraform`, `Python`, `TFLint`, `Checkov`, `Helm`) and passed all `55` Python unit tests + `scripts/check.py` (`59` mock Terraform tests). |
| **11** | **DEVELOPMENT** | In progress | Created the `k8s-apps` deployment overlay in `DC-DCCLOUD-CTO/deploy/environments/k8s-apps/` and updated `.gitignore`. Small Dockerfile fixes in the app sub-repo will be done next. |
| **12** | **TESTING** | Next up | Checked YAML syntax on new files; full automated test run (`kustomize`, `bandit`, `pytest`, `check.py`) will run after Step 11 finishes. |
| **13** | **SECURITY REVIEW** | Pending | Run `checkov`, `bandit`, and a full security checklist (non-root pods, no hardcoded secrets, HTTPS plan). |
| **14** | **CODE REVIEW** | Pending | Review all code changes for clarity, safety, and matching documentation. |
| **15** | **PREVIEW DEPLOYMENT** | Live in lab | Running on `k8s-apps`: `DC-CTO Console` (`:30085`), `CloudOps` (`:30090`), `EduTrack` (`:30080`), `FreshMart` (`:30095`), all reachable via `192.168.88.14`. |
| **16** | **QA TESTING** | Partially done | Verified web UIs return `HTTP 200` and AI assistant replies using `llama3.2:3b` with confirmation tokens; full QA sign-off runs after Step 14. |
| **17** | **PRODUCTION DEPLOY** | Blocked (needs inputs) | Waiting on production requirements: **HTTPS** certificates, **multi-node HA**, **remote encrypted Terraform state**, **backups/DR**, and final human approval. |
| **18** | **MONITORING** | Pending | Deploy OpenTelemetry Collector, Prometheus, and Grafana dashboards with clear alerts and L1/L2 recovery runbooks. |
