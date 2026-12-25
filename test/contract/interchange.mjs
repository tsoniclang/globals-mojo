import { webcrypto } from "node:crypto";
import assert from "node:assert/strict";

const subtle = webcrypto.subtle;
const message = new TextEncoder().encode("exchange");

function literal(bytes) {
    return "[" + Array.from(bytes).join(", ") + "]";
}

function fieldBytes(field) {
    assert.match(field, /^\d+(?:-\d+)*$/);
    const parts = field.split("-");
    const out = new Uint8Array(parts.length);
    for (let i = 0; i < parts.length; i += 1) {
        const value = Number(parts[i]);
        assert.ok(Number.isInteger(value) && value >= 0 && value <= 255, "byte literal");
        out[i] = value;
    }
    return out;
}

function tagged(lines, tag) {
    const found = lines.filter((line) => line.startsWith(tag + ","));
    assert.equal(found.length, 1, "one " + tag + " line");
    return found[0].split(",");
}

function clientSource(ecPub, ecSig, edPub, edSig, xPub) {
    return `import {
    crypto, console, EcKeyGenParams, EcKeyImportParams, EcdsaParams, Ed25519Params,
    X25519Params, X25519KeyDeriveParams
} from "js:globals";
function encode(bytes: Slice<uint8>): string {
    let out = "";
    for (let i: uint32 = 0; i < bytes.count; i += 1) {
        if (i !== 0) {
            out += "-";
        }
        out += \`\${bytes[i]}\`;
    }
    return out;
}
async function ecdsa(nodePub: owned<uint8[]>, nodeSig: owned<uint8[]>): Task<void> {
    const api = crypto.subtle();
    const verifier = await api.importKey("raw", move(nodePub), new EcKeyImportParams("ECDSA", "P-256"), false, ["verify"]);
    if (!await api.verify(new EcdsaParams("ECDSA", "SHA-256"), verifier, move(nodeSig), "exchange".toBytes())) {
        throw new Error("node ECDSA signature");
    }
    const pair = await api.generateKey(new EcKeyGenParams("ECDSA", "P-256"), true, ["sign", "verify"]);
    const raw = await api.exportKey("raw", pair.publicKey);
    const sig = await api.sign(new EcdsaParams("ECDSA", "SHA-256"), pair.privateKey, "exchange".toBytes());
    console.log("p256," + encode(raw) + "," + encode(sig));
}
async function edwards(nodePub: owned<uint8[]>, nodeSig: owned<uint8[]>): Task<void> {
    const api = crypto.subtle();
    const verifier = await api.importKey("raw", move(nodePub), new Ed25519Params("Ed25519"), false, ["verify"]);
    if (!await api.verify(new Ed25519Params("Ed25519"), verifier, move(nodeSig), "exchange".toBytes())) {
        throw new Error("node Ed25519 signature");
    }
    const pair = await api.generateKey(new Ed25519Params("Ed25519"), true, ["sign", "verify"]);
    const raw = await api.exportKey("raw", pair.publicKey);
    const sig = await api.sign(new Ed25519Params("Ed25519"), pair.privateKey, "exchange".toBytes());
    console.log("ed25519," + encode(raw) + "," + encode(sig));
}
async function exchange(nodePub: owned<uint8[]>): Task<void> {
    const api = crypto.subtle();
    const peer = await api.importKey("raw", move(nodePub), new X25519Params("X25519"), false, []);
    const pair = await api.generateKey(new X25519Params("X25519"), true, ["deriveBits"]);
    const raw = await api.exportKey("raw", pair.publicKey);
    const bits = await api.deriveBits(new X25519KeyDeriveParams("X25519", peer), pair.privateKey, 256);
    console.log("x25519," + encode(raw) + "," + encode(bits));
}
export async function main(): Task<void> {
    await ecdsa(${literal(ecPub)}, ${literal(ecSig)});
    await edwards(${literal(edPub)}, ${literal(edSig)});
    await exchange(${literal(xPub)});
}
`;
}

export async function cryptoClient() {
    const ec = await subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
    const ed = await subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]);
    const x = await subtle.generateKey({ name: "X25519" }, true, ["deriveBits"]);
    const ecPub = new Uint8Array(await subtle.exportKey("raw", ec.publicKey));
    const edPub = new Uint8Array(await subtle.exportKey("raw", ed.publicKey));
    const xPub = new Uint8Array(await subtle.exportKey("raw", x.publicKey));
    const ecSig = new Uint8Array(await subtle.sign({ name: "ECDSA", hash: "SHA-256" }, ec.privateKey, message));
    const edSig = new Uint8Array(await subtle.sign({ name: "Ed25519" }, ed.privateKey, message));
    const source = clientSource(ecPub, ecSig, edPub, edSig, xPub);
    async function check(output) {
        const lines = output.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
        assert.equal(lines.length, 3, "three output lines");
        const p = tagged(lines, "p256");
        const pPub = fieldBytes(p[1]);
        const pSig = fieldBytes(p[2]);
        assert.equal(pPub.length, 65);
        const pKey = await subtle.importKey("raw", pPub, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
        assert.ok(await subtle.verify({ name: "ECDSA", hash: "SHA-256" }, pKey, pSig, message), "client ECDSA signature");
        const e = tagged(lines, "ed25519");
        const ePub = fieldBytes(e[1]);
        const eSig = fieldBytes(e[2]);
        assert.equal(ePub.length, 32);
        const eKey = await subtle.importKey("raw", ePub, { name: "Ed25519" }, false, ["verify"]);
        assert.ok(await subtle.verify({ name: "Ed25519" }, eKey, eSig, message), "client Ed25519 signature");
        const xl = tagged(lines, "x25519");
        const xClientPub = fieldBytes(xl[1]);
        const xShared = fieldBytes(xl[2]);
        assert.equal(xClientPub.length, 32);
        assert.equal(xShared.length, 32);
        const peer = await subtle.importKey("raw", xClientPub, { name: "X25519" }, false, []);
        const expected = new Uint8Array(await subtle.deriveBits({ name: "X25519", public: peer }, x.privateKey, 256));
        assert.ok(xShared.every((byte, i) => byte === expected[i]), "X25519 shared bits");
    }
    return { source, check };
}
