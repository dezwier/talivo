// Talivo's Railway services, as code (Railway Infrastructure as Code; replaces railway.toml).
// It owns only the services built from this repo: the database, its volume and every variable
// stay in the Railway dashboard. Taking a service out of this file deletes it on the next apply.
//
// Nothing applies on a push. After changing this file:
//   railway link --project 5c0c57fd-3d88-4614-976e-9081d3026e4a --environment staging
//   railway config plan     # what would change
//   railway config apply
// Production: make promote plans it before moving main and applies it after (learnfromdata
// shared/deploy README, "Railway services").
import { defineRailway, github, project, service } from "railway/iac";

export const partial = "talivo";

export default defineRailway((ctx) => {
  const staging = ctx.isEnvironment("staging");
  // Staging deploys development, production deploys main (make promote).
  const talivo = github("dezwier/talivo", {
    branch: staging ? "development" : "main",
    checkSuites: false,
    rootDirectory: "/api",
  });
  const region = "europe-west4-drams3a";
  const dockerfile = { buildEnvironment: "V3", builder: "DOCKERFILE", dockerfilePath: "Dockerfile" } as const;

  const api = service("api", {
    source: talivo,
    build: dockerfile,
    start: 'sh -c "uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"',
    healthcheck: "/ready",
    healthcheckTimeout: 300,
    preDeploy: "alembic upgrade head",
    replicas: { [region]: 1 },
    // Staging's API sleeps when idle.
    ...(staging ? { deploy: { sleepApplication: true } } : {}),
    networking: { privateNetworkEndpoint: "archipelago" },
  });
  const worker = service("worker", {
    source: talivo,
    build: { ...dockerfile, buildCommand: "" },
    start: "python -m app.worker",
    replicas: { [region]: 1 },
    networking: { privateNetworkEndpoint: "arq-worker" },
  });
  const workerAdmin = service("worker-admin", {
    source: talivo,
    build: { ...dockerfile, buildCommand: "" },
    start: "python -m app.worker --queue admin",
    replicas: { [region]: 1 },
    networking: { privateNetworkEndpoint: "arq-worker-copy" },
  });
  // Keep the staging service but never schedule it. Railway may start an
  // unscheduled service once on deployment, so staging exits without running jobs.
  const cron = service("cron", {
    source: talivo,
    build: dockerfile,
    start: staging ? "/bin/true" : "python -m app.crons.runner",
    replicas: { [region]: 1 },
    deploy: { cronSchedule: staging ? null : "*/15 * * * *", restartPolicyType: "NEVER" },
    networking: { privateNetworkEndpoint: "trophy-cron" },
  });

  // The project id pins the file to this project (deploy promote reads it too).
  return project("talivo", {
    id: "5c0c57fd-3d88-4614-976e-9081d3026e4a",
    variables: { managed: false },
    resources: [api, worker, workerAdmin, cron],
  });
});
