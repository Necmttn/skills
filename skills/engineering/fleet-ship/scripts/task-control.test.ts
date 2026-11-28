import { expect, test } from "bun:test";
import { mkdtempSync, writeFileSync, symlinkSync, existsSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const cli = new URL("./fleet.ts", import.meta.url).pathname;
const graph = {version:1,control:"verified",epic:"test",repo:"owner/repo",plan:{path:"plan",sha:"x"},integration_branch:"epic/test",chunks:[{id:"a",title:"A",kind:"impl",lane:"mechanical",deps:[],acceptance:"tests",outputs:["commit","report"]}]};
const run = (dir: string, args: string[]) => Bun.spawnSync(["bun",cli,...args],{env:{...process.env,FLEET_SLUG:"mac"},stdout:"pipe",stderr:"pipe"});

test("concurrent writers cannot claim the same task; force cannot bypass attempt checks", async () => {
  const dir = mkdtempSync(join(tmpdir(),"fleet-control-"));
  try {
    writeFileSync(join(dir,"graph.json"),JSON.stringify(graph));
    const processes = ["one","two"].map(token => Bun.spawn(["bun",cli,"log",dir,"fleet.chunk.spawned","mac/a",`attempt=${token}`,`session=${token}`],{env:{...process.env,FLEET_SLUG:"mac"},stdout:"pipe",stderr:"pipe"}));
    const codes = await Promise.all(processes.map(p=>p.exited));
    expect(codes.sort()).toEqual([0,2]);
    const lines = readdirSync(dir).filter(f=>f.startsWith("ledger.")).flatMap(f=>readFileSync(join(dir,f),"utf8").trim().split("\n"));
    expect(lines.length).toBe(1);
    const owner = JSON.parse(lines[0]!).data.attempt;
    const ledger = join(dir,"ledger.mac.jsonl");
    const direct = run(dir,["log",ledger,"fleet.chunk.merged","mac/a"]);
    expect(direct.exitCode).toBe(2);
    expect(direct.stderr.toString()).toContain("directory target");
    const alias = join(dir,"ledger.alias.jsonl");
    expect(existsSync(ledger)).toBe(true);
    symlinkSync(ledger,alias);
    const aliasDenied = run(dir,["log",alias,"fleet.chunk.merged","mac/a"]);
    expect(aliasDenied.exitCode).toBe(2);
    expect(aliasDenied.stderr.toString()).toContain("directory target");
    const newDenied = run(dir,["log",join(dir,"ledger.new.jsonl"),"fleet.chunk.merged","mac/a"]);
    expect(newDenied.exitCode).toBe(2);
    expect(newDenied.stderr.toString()).toContain("directory target");

    const denied = run(dir,["log","--force",dir,"fleet.chunk.built","mac/a","attempt=stale","session=stale","reason=override"]);
    expect(denied.exitCode).toBe(2);
    const deniedAccess = run(dir,["log",dir,"fleet.chunk.building","mac/a",`attempt=${owner}`,`session=${owner}`]);
    expect(deniedAccess.exitCode).toBe(2);
    expect(deniedAccess.stderr.toString()).toContain("access probe");
    const identity = [`attempt=${owner}`,`session=${owner}`];
    expect(run(dir,["log",dir,"fleet.access.probed","mac/a",...identity,"origin=agent","cwd=/repo","write=true","git=true"]).exitCode).toBe(0);
    expect(run(dir,["log",dir,"fleet.chunk.building","mac/a",...identity]).exitCode).toBe(0);
    const reset = run(dir,["log","--force",dir,"fleet.chunk.assigned","mac/a",...identity,"reason=reset"]);
    expect(reset.exitCode).toBe(2);
    expect(reset.stderr.toString()).toContain("assignment cannot reset");
    const tasks = run(dir,["tasks",dir]);
    expect(tasks.exitCode).toBe(0);
    expect(tasks.stdout.toString()).toContain(`attempt=${owner}`);
  } finally { rmSync(dir,{recursive:true,force:true}); }
});

test("the agent probe tests Git writes and removes temporary files", () => {
  const dir = mkdtempSync(join(tmpdir(),"fleet-probe-"));
  try {
    expect(Bun.spawnSync(["git","init","--quiet",dir]).exitCode).toBe(0);
    const script = new URL("./access-probe.py",import.meta.url).pathname;
    const result = Bun.spawnSync(["python3",script,"--cwd",dir,"--attempt","one","--session","session","--herdr-socket",join(dir,"absent.sock")],{stdout:"pipe",stderr:"pipe"});
    expect(result.exitCode).toBe(1);
    expect(JSON.parse(result.stdout.toString())).toMatchObject({write:true,git:true,herdr:false,origin:"agent",attempt:"one"});
    expect(readdirSync(dir).filter(p=>p.startsWith(".fleet-access-"))).toEqual([]);
    expect(readdirSync(join(dir,".git")).filter(p=>p.startsWith(".fleet-access-"))).toEqual([]);
  } finally { rmSync(dir,{recursive:true,force:true}); }
});

test("an HTTP error still proves network transport", async () => {
  const dir = mkdtempSync(join(tmpdir(),"fleet-network-"));
  const server = Bun.serve({port:0,hostname:"127.0.0.1",fetch:()=>new Response(null,{status:405})});
  try {
    expect(Bun.spawnSync(["git","init","--quiet",dir]).exitCode).toBe(0);
    const script = new URL("./access-probe.py",import.meta.url).pathname;
    const proc = Bun.spawn(["python3",script,"--cwd",dir,"--attempt","one","--session","session","--network-url",server.url.toString()],{env:{...process.env,HERDR_SOCKET_PATH:""},stdout:"pipe",stderr:"pipe"});
    expect(await proc.exited).toBe(0);
    expect(JSON.parse(await new Response(proc.stdout).text()).network).toBe(true);
  } finally { server.stop(true); rmSync(dir,{recursive:true,force:true}); }
});
