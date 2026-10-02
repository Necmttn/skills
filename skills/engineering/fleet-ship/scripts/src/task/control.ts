import type { Graph, Chunk } from "../graph/Graph.ts";
import type { FleetEvent, FleetData } from "../ledger/Event.ts";
import { bareId } from "../ledger/fold.ts";

export const BLOCK_REASONS = ["permission", "auth", "network", "runtime", "quota", "dependency", "human"] as const;
export const text = (v: unknown): string | null => typeof v === "string" && v.trim() !== "" ? v : null;
export const taskEvents = (events: ReadonlyArray<FleetEvent>, id: string) => {
  const seen = new Set<string>();
  return events.filter(e => {
    if (seen.has(e.id)) return false;
    seen.add(e.id);
    return bareId(e.subject) === id && (e.type.startsWith("fleet.chunk.") || e.type === "fleet.access.probed");
  });
};

/** Validate the verified mode. The caller holds the epic write lock until append. */
export const controlError = (graph: Graph, events: ReadonlyArray<FleetEvent>, type: string, subject: string, data: FleetData): string | null => {
  if (graph.control !== "verified" || (!type.startsWith("fleet.chunk.") && type !== "fleet.access.probed")) return null;
  const id = bareId(subject);
  const spec = graph.chunks.find(c => c.id === id);
  if (!spec) return `unknown task ${id}`;
  const history = taskEvents(events, id);
  const stages = history.filter(e => e.type.startsWith("fleet.chunk."));
  const last = stages.at(-1);
  const claim = [...stages].reverse().find(e => ["fleet.chunk.spawned", "fleet.chunk.building"].includes(e.type));
  const stage = type.slice("fleet.chunk.".length);
  const attempt = text(data.attempt);
  if (type === "fleet.access.probed") {
    if (!attempt || !text(data.session) || !text(data.cwd) || data.origin !== "agent") return "access probe requires attempt, session, cwd, origin=agent";
    for (const check of ["write", "git", "herdr", "network"]) {
      if (data[check] !== undefined && typeof data[check] !== "boolean") return `access ${check} must be true or false`;
    }
    return null;
  }
  if (stage === "assigned") return claim ? "task already has an attempt; assignment cannot reset it" : null;
  if (!attempt || !text(data.session)) return `${stage} requires attempt=<unique-token> session=<session-id>`;
  if (claim && claim.data.attempt !== attempt) {
    if (stages.some(e => e.data.attempt === attempt)) return "attempt is superseded; replacement token must be new";
    const replacement = ["spawned", "building"].includes(stage) && ["fleet.chunk.blocked", "fleet.chunk.error"].includes(last?.type ?? "");
    if (!replacement || data.supersedes !== claim.data.attempt || !text(data.replacement_reason) || last?.data.reason === "human") return `attempt ${String(claim.data.attempt)} owns ${id}; replacement requires a blocked/error task, supersedes and replacement_reason`;
  } else if (claim && claim.data.session !== data.session) return "session does not match the current attempt";
  if (!claim && !["spawned", "building"].includes(stage)) return "task has no attempt; log spawned first";
  if (stage === "blocked" && !(BLOCK_REASONS as readonly unknown[]).includes(data.reason)) return `blocked reason must be ${BLOCK_REASONS.join("|")}`;
  if (stage === "building") {
    const probe = [...history].reverse().find(e => e.type === "fleet.access.probed" && e.data.attempt === attempt && e.data.session === data.session);
    const blocked = history.map((e, i) => e.type === "fleet.chunk.blocked" && ["permission", "network", "auth", "runtime"].includes(String(e.data.reason)) ? i : -1).reduce((a, b) => Math.max(a, b), -1);
    if (!probe || history.indexOf(probe) <= blocked) return "building requires a new access probe from this agent attempt";
    const required = spec.required_access ?? ["write", "git"];
    const failed = required.filter(check => probe.data[check] !== true);
    if (failed.length) return `access probe fails required checks: ${failed.join(", ")}`;
  }
  if (stage === "built") {
    const missing = (spec.outputs ?? []).filter(key => !text(data[key]));
    if (missing.length) return `built requires outputs: ${missing.join(", ")}`;
  }
  if (stage === "merged") {
    const incomplete = childrenOf(graph, id).filter(child => {
      return !taskComplete(taskEvents(events, child.id));
    });
    if (incomplete.length) return `parent waits on children: ${incomplete.map(c => c.id).join(", ")}`;
  }
  if (stage === "in_review" && !text(data.commit)) return "in_review requires commit=<reviewed-sha>";
  if (["gated", "merged"].includes(stage)) {
    const review = [...stages].reverse().find(e => e.type === "fleet.chunk.in_review" && e.data.attempt === attempt);
    const changed = stages.map((e, i) => ["fleet.chunk.building", "fleet.chunk.built"].includes(e.type) ? i : -1).reduce((a, b) => Math.max(a, b), -1);
    if (!review || stages.indexOf(review) <= changed || !text(data.commit) || data.commit !== review.data.commit) return `review current commit before ${stage}; reviewed=${String(review?.data.commit ?? "none")}`;
    if (stage === "merged" && spec.hold === "human" && data.approval_commit !== data.commit) return "held merge requires approval_commit matching the reviewed commit";
  }
  return null;
};

export const childrenOf = (graph: Graph, parent: string): ReadonlyArray<Chunk> => graph.chunks.filter(c => c.parent === parent);

/** Preserve one task state when a replacement moves to another machine subject. */
export const normalizeTaskSubjects = (events: ReadonlyArray<FleetEvent>): ReadonlyArray<FleetEvent> => {
  const subjects = new Map<string, string>();
  for (const event of events) if (event.type.startsWith("fleet.chunk.")) subjects.set(bareId(event.subject), event.subject);
  return events.map(event => event.type.startsWith("fleet.chunk.") ? {...event, subject: subjects.get(bareId(event.subject)) ?? event.subject} : event);
};

export const taskComplete = (history: ReadonlyArray<FleetEvent>): boolean => {
  const stages = history.filter(e => e.type.startsWith("fleet.chunk."));
  const last = stages.at(-1);
  if (!last || !["fleet.chunk.merged", "fleet.chunk.dogfooded", "fleet.chunk.archived", "fleet.chunk.closed"].includes(last.type)) return false;
  const merge = stages.map((e, i) => e.type === "fleet.chunk.merged" && e.data.attempt === last.data.attempt ? i : -1).reduce((a,b) => Math.max(a,b), -1);
  const rebuild = stages.map((e, i) => e.type === "fleet.chunk.building" ? i : -1).reduce((a,b) => Math.max(a,b), -1);
  return merge > rebuild;
};
