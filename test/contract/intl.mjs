// ICU owns these labels. Different versions can ship different translations.
export function checkIntl(output) {
    const [native, ...lines] = output.trimEnd().split("\n");
    const node = process.versions.icu;
    console.log(`ICU versions for Mojo ${native} and Node ${node}`);
    const locales = ["de-DE", "es-ES", "ar-EG", "ja-JP"];
    if (!/^\d+\.\d+(\.\d+){0,2}$/.test(native) || lines.length !== locales.length * 3 || lines.some(line => !line)) {
        throw new Error("Missing ICU version or empty label, list or number");
    }
    if (native !== node) return;
    const expected = locales.flatMap(locale => [
        new Intl.DisplayNames(locale, { type: "region" }).of("CA"),
        new Intl.ListFormat(locale).format(["a", "b", "c"]),
        new Intl.NumberFormat(locale).format(12345.67)
    ]);
    for (const [index, line] of expected.entries()) {
        if (line !== lines[index]) throw new Error(`ICU difference at ${index}, expected ${line}, got ${lines[index]}`);
    }
}
