import {
    crypto,
    AesKeyGenParams,
    AesGcmParams,
    EcKeyGenParams,
    EcKeyImportParams,
    EcdsaParams
} from "js:globals";

export async function main(): Task<void> {
    const api = crypto.subtle();
    const pair = await api.generateKey(new EcKeyGenParams("ECDSA", "P-256"), true, ["sign", "verify"]);
    const privateJwk = await api.exportJwk(pair.privateKey);
    const signer = await api.importKey("jwk", move(privateJwk), new EcKeyImportParams("ECDSA", "P-256"), false, ["sign"]);
    const signed = await api.sign(new EcdsaParams("ECDSA", "SHA-256"), signer, "pass".toBytes());
    if (!await api.verify(new EcdsaParams("ECDSA", "SHA-256"), pair.publicKey, move(signed), "pass".toBytes())) {
        throw new Error("JWK signature");
    }
    const wrapping = await api.generateKey(new AesKeyGenParams("AES-GCM", 256), true, ["wrapKey", "unwrapKey"]);
    let iv: uint8[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    crypto.getRandomValues(iv);
    const wrapped = await api.wrapKey("pkcs8", pair.privateKey, wrapping, new AesGcmParams("AES-GCM", iv));
    const unwrapped = await api.unwrapKey(
        "pkcs8", move(wrapped), wrapping, new AesGcmParams("AES-GCM", iv),
        new EcKeyImportParams("ECDSA", "P-256"), false, ["sign"]
    );
    const again = await api.sign(new EcdsaParams("ECDSA", "SHA-256"), unwrapped, "pass".toBytes());
    if (!await api.verify(new EcdsaParams("ECDSA", "SHA-256"), pair.publicKey, move(again), "pass".toBytes())) {
        throw new Error("unwrapped signature");
    }
    let denied = false;
    try {
        await api.exportJwk(unwrapped);
    } catch (error) {
        if (!error.message.startsWith("ERR_INVALID_ACCESS")) throw move(error);
        denied = true;
    }
    if (!denied) throw new Error("non-extractable key exported");
    let publicJwk = await api.exportJwk(pair.publicKey);
    publicJwk.y = null;
    let rejected = false;
    try {
        await api.importKey("jwk", move(publicJwk), new EcKeyImportParams("ECDSA", "P-256"), false, ["verify"]);
    } catch (error) {
        if (!error.message.startsWith("ERR_INVALID_ARG_VALUE:")) throw move(error);
        rejected = true;
    }
    if (!rejected) throw new Error("incomplete public JWK accepted");
}
