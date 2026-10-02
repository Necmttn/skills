import { describe, expect, test } from "bun:test";
import type { Graph } from "../graph/Graph.ts";
import { checkGraph } from "../graph/check.ts";
import { event } from "../testing/fixture.ts";
import { controlError, taskEvents, normalizeTaskSubjects } from "./control.ts";
import { fold } from "../ledger/fold.ts";

const graph: Graph = {version: 1, control: "verified", epic: "trial", repo: "owner/repo", plan: {path:"plan",sha:"x"}, integration_branch:"epic/trial", chunks:[{id:"a",title:"A",kind:"impl",lane:"mechanical",deps:[],acceptance:"tests",hold:"human"}]};
const identity = {attempt:"t1",session:"s1"};
const spawned = event("fleet.chunk.spawned","mac/a",identity);
const probe = event("fleet.access.probed","mac/a",{...identity,origin:"agent",cwd:"/repo",write:true,git:true});
const building = event("fleet.chunk.building","mac/a",identity);
const built = event("fleet.chunk.built","mac/a",{...identity,commit:"aaa"});
const review = event("fleet.chunk.in_review","mac/a",{...identity,commit:"aaa"});

describe("verified task control", () => {
  test("legacy graphs retain their behavior", () => {
    const {control, ...legacy} = graph;
    expect(controlError(legacy,[],"fleet.chunk.building","mac/a",{})).toBeNull();
  });
  test("agent access, attempt, and session must match", () => {
    expect(controlError(graph,[spawned],"fleet.chunk.building","mac/a",identity)).toContain("access probe");
    expect(controlError(graph,[spawned,probe],"fleet.chunk.building","mac/a",identity)).toBeNull();
    expect(controlError(graph,[spawned,probe],"fleet.chunk.building","mac/a",{...identity,session:"wrong"})).toContain("session");
    expect(controlError(graph,[spawned,probe],"fleet.chunk.building","remote/a",{attempt:"t2",session:"s2"})).toContain("owns");
  });
  test("permission failure requires a later passing probe; human holds do not permit replacement", () => {
    const blocked = event("fleet.chunk.blocked","mac/a",{...identity,reason:"permission"});
    expect(controlError(graph,[spawned,probe,building,blocked],"fleet.chunk.building","mac/a",identity)).toContain("new access");
    const failed = event("fleet.access.probed","mac/a",{...probe.data,git:false});
    expect(controlError(graph,[spawned,building,blocked,failed],"fleet.chunk.building","mac/a",identity)).toContain("git");
    expect(controlError(graph,[spawned,building,blocked,probe],"fleet.chunk.building","mac/a",identity)).toBeNull();
    expect(controlError(graph,[spawned,event("fleet.chunk.blocked","mac/a",{...identity,reason:"human"})],"fleet.chunk.building","mac/a",{attempt:"t2",session:"s2",supersedes:"t1",replacement_reason:"dead"})).toContain("owns");
  });
  test("superseded attempts cannot report completion", () => {
    const blocked = event("fleet.chunk.blocked","mac/a",{...identity,reason:"runtime"});
    const replacement = event("fleet.chunk.spawned","remote/a",{attempt:"t2",session:"s2",supersedes:"t1",replacement_reason:"missing host"});
    expect(controlError(graph,[spawned,blocked],replacement.type,replacement.subject,replacement.data)).toBeNull();
    expect(controlError(graph,[spawned,blocked,replacement],"fleet.chunk.built","mac/a",identity)).not.toBeNull();
  });
  test("gates bind review and approval to the current commit", () => {
    const history = [spawned,probe,building,built,review];
    expect(controlError(graph,history,"fleet.chunk.gated","mac/a",{...identity,commit:"bbb"})).toContain("review current");
    expect(controlError(graph,history,"fleet.chunk.gated","mac/a",{...identity,commit:"aaa"})).toBeNull();
    expect(controlError(graph,history,"fleet.chunk.merged","mac/a",{...identity,commit:"aaa",approval_commit:"bbb"})).toContain("approval_commit");
    expect(controlError(graph,[...history,{...building,id:"rebuild"},{...built,id:"rebuilt"}],"fleet.chunk.gated","mac/a",{...identity,commit:"aaa"})).toContain("review current");
  });
  test("duplicate event ids do not change task history", () => expect(taskEvents([spawned,probe,spawned],"a")).toEqual([spawned,probe]));
  test("required outputs and queued children prevent completion", () => {
    const child = {...graph.chunks[0]!,id:"child",parent:"a",hold:null};
    const parentGraph: Graph = {...graph,chunks:[{...graph.chunks[0]!,outputs:["report"]},child]};
    expect(controlError(parentGraph,[spawned,building],"fleet.chunk.built","mac/a",identity)).toContain("report");
    expect(controlError(parentGraph,[spawned,building,built,review],"fleet.chunk.merged","mac/a",{...identity,commit:"aaa",approval_commit:"aaa"})).toContain("children");
    const childMerged = event("fleet.chunk.merged","mac/child",{});
    expect(controlError(parentGraph,[spawned,building,built,review,childMerged],"fleet.chunk.merged","mac/a",{...identity,commit:"aaa",approval_commit:"aaa"})).toBeNull();
  });
  test("machine replacement preserves the original attempt history", () => {
    const blocked = event("fleet.chunk.blocked","mac/a",{...identity,reason:"runtime"});
    const replacement = event("fleet.chunk.building","remote/a",{attempt:"t2",session:"s2"});
    const state = fold(normalizeTaskSubjects([spawned,building,blocked,replacement]));
    expect(state.chunks.size).toBe(1);
    const attempts = state.chunks.get("remote/a")!.attempts;
    expect(attempts.map(a=>a.token)).toEqual(["t1","t2"]);
    expect(attempts[0]!.terminal).toBe("superseded");
    expect(attempts[1]!.session).toBe("s2");
  });
  test("unknown and cyclic parents fail graph validation", () => {
    expect(checkGraph({...graph,chunks:[{...graph.chunks[0]!,parent:"unknown"}]}).map(f=>f.code)).toContain("G130");
    expect(checkGraph({...graph,chunks:[{...graph.chunks[0]!,parent:"a"}]}).map(f=>f.code)).toContain("G131");
  });
});
