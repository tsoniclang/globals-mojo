import { console, fetch } from "js:globals";

export async function main(): Task<void> {
    try {
        await fetch("http://missing.invalid./");
        throw new Error("fetched a missing host");
    } catch (error) {
        if (error.message.startsWith("ENOTFOUND:")) return;
        if (!error.message.startsWith("EAI_AGAIN:")) throw move(error);
        console.log("EAI_AGAIN: resolver unavailable");
    }
}
