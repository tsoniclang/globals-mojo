import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { root } from "../../scripts/take-form.mjs";

const source = resolve(process.env.GLOBALS_JS ?? process.env.FORM_SOURCE ?? join(root, "../globals-js"));
export const { changes, pairs } = await import(pathToFileURL(join(source, "contract/cases/url/urls.mjs")));
