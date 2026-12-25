// All certificate material stays in the private directory of this run.
export async function preparePeers(run, folder) {
    const subject = "/CN=localhost";
    const names = "subjectAltName=DNS:localhost,IP:127.0.0.1";
    const key = ["-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-noenc"];
    const commands = [
        ["req", ...key, "-x509", "-days", "2", "-subj", subject, "-addext", names, "-keyout", "key.pem", "-out", "cert.pem"],
        ["x509", "-in", "cert.pem", "-signkey", "key.pem", "-not_before", "20200101000000Z",
            "-not_after", "20200102000000Z", "-out", "expired.pem"],
        ["pkcs12", "-export", "-inkey", "key.pem", "-in", "cert.pem", "-passout", "pass:fixture", "-out", "identity.p12"],
        ["req", ...key, "-x509", "-days", "2", "-subj", "/CN=local test authority",
            "-addext", "basicConstraints=critical,CA:TRUE", "-keyout", "ca.key", "-out", "ca.pem"],
        ["req", "-new", "-key", "key.pem", "-subj", subject, "-addext", names, "-out", "peer.csr"],
        ["x509", "-req", "-in", "peer.csr", "-copy_extensions", "copy", "-CA", "ca.pem",
            "-CAkey", "ca.key", "-days", "2", "-out", "signed.pem"]
    ];
    for (const args of commands) {
        const result = await run("openssl", args, folder);
        if (!result.ok) throw new Error("Local TLS setup failed. " + result.errors);
    }
}
