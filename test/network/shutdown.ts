import { crypto, Pbkdf2Params, RsaHashedKeyGenParams } from "js:globals";

declare function argument(index: uint32): string;
declare function fixture(name: string): string;

export async function main(): Task<void> {
    const mode = argument(1);
    if (mode === "") return;
    const api = crypto.subtle();
    if (mode === "derive") {
        const base = await api.importKey("raw", "fixture".toBytes(), "PBKDF2", false, ["deriveBits"]);
        const salt = "test input".toBytes();
        const pending = api.deriveBits(new Pbkdf2Params("PBKDF2", "SHA-256", salt, 100000), base, 256);
    } else if (mode === "generate") {
        const exponent: uint8[] = [1, 0, 1];
        const params = new RsaHashedKeyGenParams("RSA-PSS", 2048, exponent, "SHA-256");
        const pending = api.generateKey(move(params), false, ["sign", "verify"]);
    } else throw new Error("Unexpected test mode");
}
