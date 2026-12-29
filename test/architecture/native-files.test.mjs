import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join, relative, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const root = resolve(import.meta.dirname, "../..");
const compiler = process.env.TSONIC_ROOT ?? join(root, "../tsonic");
const moduleFile = join(compiler, "test/architecture/native-files.mjs");
const { checkNativeFiles } = await import(pathToFileURL(moduleFile).href);

const approved = [];
// Frozen unapproved source. Retire a row with its file. Never add rows here.
const remaining = [
    ["src/__init__.mojo", 1, "24567354165f65b93e4068b3b9010f15cb4b981e3762e7e7891a969466950059"],
    ["src/console/__init__.mojo", 178, "20f1a46ce0edbde35b5e19f9abd8d75680fd4c40fccb2b3dafe4521ea7b2eb40"],
    ["src/crypto/__init__.mojo", 1, "7becf08b549ec0d14362abe2ef769460c96858ee00df23db35cea44d2741fc15"],
    ["src/crypto/bytes.mojo", 30, "c28629fee64d06321904f45e9d9e84b1530e37df4f95c69e5cc32f72f64f3d02"],
    ["src/crypto/cipher.mojo", 191, "09c96f4ff276ff18ccd247849b1adc9b5ebb2f27f53c52eca9afad726effecb3"],
    ["src/crypto/derivation.mojo", 122, "eaa958659c29bd7e2855833dd7cf0f9b2a6dfcbcd7adf8a8d54d8cce68d0078d"],
    ["src/crypto/derive.mojo", 128, "cc1a7dc229df4c0ee94e1efb91092ec0a6e0d6dd72bcaa0db49edea8814daab1"],
    ["src/crypto/fields.mojo", 337, "f99ca8478af79cea8485ef1fcab3a0e81467ec12c6207ed97c7a00fea9c73269"],
    ["src/crypto/functions.mojo", 108, "bb76aa2811c80a744de45719c158a56ec39e648b4b92b115d203012f0e344499"],
    ["src/crypto/handles.mojo", 18, "84f31b1f6ccb172d6abf6963e7ce7fbc999f4d303ce93b7be11041fed5072bae"],
    ["src/crypto/keys.mojo", 178, "eab20fd462a17aea240dad587c5d5e3a20151826f43c4a045c01d94f289b8ced"],
    ["src/crypto/material.mojo", 116, "e382e476711f34a7e7605f5e841f6b02b67ee3632b39df2a6c5702792c3863d7"],
    ["src/crypto/oaep.mojo", 109, "b2e025a2b5b562beee8a3ee2819b173ae3ecde3770745b3d5888a158d1e50878"],
    ["src/crypto/pkey.mojo", 310, "b322e989f5b64836f6a5ac869f252c4e16356a0bbe5553a1e8994def34f80d60"],
    ["src/crypto/signature.mojo", 271, "3b04672f06575f5f5c741ca106ec3f51852e3c779c592f753529895ff8159441"],
    ["src/date.mojo", 111, "af2da60685925acbee39568d20cddccd744a920f75faa6cad376cbd121eb0518"],
    ["src/events/__init__.mojo", 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
    ["src/events/wake.mojo", 22, "f905d4c76fd893b90089917de55e3468a7c8aacd04983d8c0de51af20d8422da"],
    ["src/fetch/__init__.mojo", 1, "119dd65a87fd4a3f756a6bcac907b2c5e4985c6fa37686908b7e087a2321436b"],
    ["src/fetch/blob.mojo", 37, "91b4b59660e1793942444708e428cd1554e4dff5afa1134b639fea876125d024"],
    ["src/fetch/pool.mojo", 12, "10e7eca834092ab5698b992428f496e58ba68ea22688eaa5166a0cd77fb8b0ef"],
    ["src/intl/__init__.mojo", 1, "dfbcb11c358fb7f6db032888e4502e8ba79e82255485bd5f967f0a648ec3fbfc"],
    ["src/intl/collator.mojo", 132, "49aba1de76128495135a6bd437e877778f8a8acd619957b973fdd433233bbfbc"],
    ["src/intl/dates.mojo", 168, "0eecf99533b1567e0158d27cd037c459147de5da289d6a2cba760d5547489db5"],
    ["src/intl/display.mojo", 176, "f6f1c7727945f1f3c179a1a4623e8a64cba35480ff7c681d3f4ed4416b9d32e0"],
    ["src/intl/icu.mojo", 221, "e31bb462e6cee4e021a7a4ffea0942a9e7b9e2c4a8cb8cfa3c29f672f9da56f4"],
    ["src/intl/lists.mojo", 107, "6da87b7c34a1eef72c6147317d394efe500cf2c7c24220e5e38aa2d0f1150806"],
    ["src/intl/locale.mojo", 89, "37475961e7810675523c425f5c78d9d85175b42fc9e130e5293eb6e44023177d"],
    ["src/intl/numbers.mojo", 248, "0bbfbf4d5a256aa66bed5d5c050c4db4891fdb262b042a7a53a23cc9cc05dfc4"],
    ["src/intl/parts.mojo", 167, "1e0769a792c0befe8c68ffcf53daf46e86e551e6135f94149a0ef9cb17d9dfd8"],
    ["src/intl/patterns.mojo", 236, "ed3c4e438fea05ebba01e66f337adaeb077360f569a6a3a38e6fd97c458eeb09"],
    ["src/intl/plurals.mojo", 122, "2aeaddd4186d61694aacb80bf257f35513126ebe61a450d810ef71662b42b483"],
    ["src/intl/relative.mojo", 70, "87d1d8ed57e325b4407dba2e648fd82b3919ab93ef8ea56be2b2585fb1ffc6c9"],
    ["src/intl/segmenter.mojo", 101, "6dadcb3d30516e6e46a31914523db932a69fc196eec07d4f02b3af7cc9d245d3"],
    ["src/intl/tags.mojo", 262, "c4b89b20fc3d89637b4eac59810830e7a5426e873e0e2652d8da9b5b2534c1e0"],
    ["src/intl/values.mojo", 169, "c89d2ee40f45f6468ad377eee8036709af481cc5695c92e3daade8794bdc1c51"],
    ["src/math.mojo", 168, "7a3ece6182aa8d55c9111d1bc949f060f10987e1e38a0f592d02d171648080f4"],
    ["src/network/__init__.mojo", 1, "74e1baa0f08319981a2e9a1c528afe43381eed0c249747cb11d519e1a9240a75"],
    ["src/network/address.mojo", 264, "8d45ccdba23af1eaeefd6b3cc8b3fd1a6503ef193c00914cd69c02df94ad8064"],
    ["src/network/context.mojo", 491, "93d524b3f984afebf3d20a614328a39ef4525e2f4c25291e92c1478884c58b2c"],
    ["src/network/framing.mojo", 9, "2614e8036f5f2e6cb4dfd71ac4b19fe87e6d9e75f1c2b373af6bb56127d67a21"],
    ["src/network/pool.mojo", 157, "3d19e01c9be7f17f7517c17e04428d5f316bd1afec13a6b3e5e8b426deddf885"],
    ["src/network/selection.mojo", 152, "e1c4f6e6036e0832c1dae9cc866d38219bad950b679d37af4282bdae33a22116"],
    ["src/network/socket.mojo", 578, "ab4288ad3c46d1394d800a9258e0d4ba968537ed46309a1ea24574115d26392c"],
    ["src/network/tls.mojo", 503, "5e3ec547bcaa96d3a9a33d5c15cba0bab0ce5ac21fdd9f2167d80b6b3174407d"],
    ["src/number.mojo", 30, "e3cf02a488efbbb173319490e151c7160d78f48932d1c9f945f931db76af23c9"],
    ["src/performance/__init__.mojo", 1, "02f993f3ffb9a00fe19c0b6b694a5ccb8108f6251bddf24f48f1c1d1e9e473ec"],
    ["src/performance/clock.mojo", 200, "f3aa22af61c91d475b5e3636d5ee3ae6b690b83d710c3548e7866cce7d16e1a4"],
    ["src/streams/__init__.mojo", 1, "b80cd27d8c6170de049ae44aa94112ff9911a3e7cff591fde45d2a2796017c04"],
    ["src/streams/brotli.mojo", 137, "877d288638cb94df46ce5d9d033f71a52f96a9bc393cd29fceb018299cf0895d"],
    ["src/streams/compression.mojo", 256, "3b147b6b26a539fa1328f9e5aa592c6c79d3adf8cae0d51a42dbcf67d9bd7faa"],
    ["src/streams/input.mojo", 39, "4aed5ac1660d558ca057405ef0d0cff834b9d710b9c04e49ceea83e55fad2fd7"],
    ["src/subscriptions/__init__.mojo", 1, "593308dcc99dae29cd6daeec05b6e0e3aa90e1e632b319ed2b5801e4370ab242"],
    ["src/subscriptions/report.mojo", 18, "189c8b82d4b2781f6d997be409c67f16053a1de225ddcf0a64e80b9322967cd5"],
    ["src/system/__init__.mojo", 1, "9270f9807e748cff76ffa5b8ff2a391870f7cd98713aee7bbca885275c3db5e9"],
    ["src/system/clock.mojo", 32, "3cb61f9739f5a1b3c49c6186a9e0a3120dbb21295ce568def12efb3af58ab0b1"],
    ["src/system/errno.mojo", 164, "f726c69584e185b94c907b4cee863c4a969f1715ef12c131e2c3bfb04daf8b68"],
    ["src/system/libraries.mojo", 26, "6d859cb21c9c5a970da15fbc8c5ae11a433fc7cc84eba3c81193519ff96ebbb4"],
    ["src/system/linux.mojo", 70, "7a8ac25d667ee01a0a63cfff4b7d4c62ae92af209d2cc17ddcf7f9f3af6a3fd4"],
    ["src/system/loader.mojo", 66, "2f9fb8d1cd8242c7f0f0a2b74fdf29d6d1a7f57bf4011a66a7160d811c078035"],
    ["src/system/macos.mojo", 26, "8639f8f7847eda52e864229d4d2c78d46dafeed25bae315fb2525b6bacc51ed2"],
    ["src/system/openssl.mojo", 186, "c1e4d3406074129f55ac3a61c284ac32c792262cc53ba9df759c42b72097695f"],
    ["src/system/write.mojo", 63, "dad2b3b2e7ec8b15aa60540168c22608f9bdc05c425aef8dec070691e077314e"],
    ["src/text/__init__.mojo", 1, "b7f049aa7957f7180e75f09623d450f88c4c7134e44f5edbf3cd66acd6755b56"],
    ["src/text/base64.mojo", 100, "8d9a19d838d42a6975ecc3f082fe8906c294fafc07b7397944358705288c044f"],
    ["src/text/clock.mojo", 101, "77c50c9dcf311cbf4d7d1f1693196fc707a20f0ea54c4d2ae528ce2f7dca1d4b"],
    ["src/text/cstring.mojo", 17, "6cb3bd38c9fe2b1c7a79b76375aadad48de7c64b6cf1cd1aa1e596dde0c75517"],
    ["src/text/join.mojo", 18, "ecff6f5ab5b120ef1f98fe4b47852ba1b6a08e28877e18fa038245a9c27e8fc2"],
    ["src/timers/__init__.mojo", 42, "5ca9a46c449e0883ad05b47287fbe98d3f0b424ef7a419118d3bb99a0822efa4"],
    ["src/timers/handles.mojo", 89, "448e7b34b1d4920ac9167aad831c9883ae32810c7992c2f536073c100db04c56"],
    ["src/url/__init__.mojo", 1, "c2a16e7d948cc8395c04e6f4fcbe2bc3ba9452d5b9e61a4c4e013730943f3e54"],
    ["src/url/host.mojo", 94, "d4806bbcc40276e6ec571c1e6dc004e1d690e4b7c1ad1d96a313745f9613a627"],
    ["src/websocket/__init__.mojo", 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"],
    ["src/websocket/frames.mojo", 26, "fa02c7c4d5e39a0b592970c7d8706b4716ccbe16e397dfe015df07c339ded659"],
    ["src/websocket/lifetime.mojo", 9, "d14743e53979b260e1844fd014dda0b11e7cfdc6b0c3530ac849e48952b1fa73"],
    ["test/cost/web.mojo", 54, "e523217a888b3b74aa41aea66f192165567b2f7da9ba0a049ffa293ece07a4f5"],
    ["test/native/base64.mojo", 29, "269b0d09b5ad4638c899a98cd63e135f5f5f0c792de70d01be2c42b2d87b7d3d"],
    ["test/native/blob.mojo", 20, "3c9829b851a7a2eb1c86f7091777a1451c2e19105b7cbf926d63595fd1613c7c"],
    ["test/native/brotli.mojo", 59, "813281cddcbdcc000867eadfdb41b7f5973a4800e0846735b8ca5e5f550f1a65"],
    ["test/native/compression.mojo", 179, "28c107f24ccdc66bae74bfaeae7fab3a235227558fcb1acb36f79deb119450ea"],
    ["test/native/console.mojo", 16, "15aff21d474c1323f28335754fc2144920d83eae3411aa0064d25214f232a386"],
    ["test/native/date.mojo", 10, "1e45903a021683ff1300d96f919e6298f2688a37e7225f9c8521d495a92912f8"],
    ["test/native/domain.mojo", 31, "3ace8391fe2fd6e99f386c769353a303eeb07459c42b70ce3c3b2b49891bcfcf"],
    ["test/native/errno.mojo", 22, "bfe6ddc2fbb856d5d2c23ffbac1090225782ddc1038e09538c0e8a521842399e"],
    ["test/native/frames.mojo", 37, "99315834415a563f9c3c2d3538b6798683e1e19085979cb9843bd916ea66a549"],
    ["test/native/intl.mojo", 50, "7a6b31657324a486c7de539e28cac237dc05de8f2ad3e059e96daf12c7a33688"],
    ["test/native/join.mojo", 62, "f6cdaa8f1cdf1ba688313b6b2f1dc5972db4fb59a88596d2e544c984a7dbdef0"],
    ["test/native/localtime.mojo", 11, "7ac51b658653967ca7f45c47e08040af5454958c64c7dc553ea5069cd13183d1"],
    ["test/native/math.mojo", 88, "bf1a56f2b963c35cc7a65ebecc8386bd9edc94d7d1cd8cdc0d7903d21beeb774"],
    ["test/native/number.mojo", 47, "5911fc1e45d4f26d84971fd5423fb38660db39b3a47df91da5e45d434792ba09"],
    ["test/native/openssl.mojo", 74, "cfe7669727445a8ec09c18bc165786f8c8ba040b0a996d67408f196d2be686ca"],
    ["test/native/performance.mojo", 44, "7edae9089e0896cb0e9866b8cb5af5073374f863972845fb1711607f342c6335"],
    ["test/native/pipe.mojo", 86, "5076d84cad8d4764cf3dd52c36cb6cbc353c165cf6841d5aec7f9cae47881cdd"],
    ["test/native/pool.mojo", 128, "8ee1e3f1ebf7f0399882afbd64d52067e5e0e16631bcfa5fe030e0599f0f632c"],
    ["test/network/peer.mojo", 11, "93b937b404a014ee87e211f5d7fcb2f5c2f3409d35181eaa61fbda409bbc31e8"],
    ["test/network/socket.mojo", 381, "09f6e3048217ea4e6acc7aaeb1cf6e2b4db891a9d6a99dad568af54983f747ae"],
    ["test/network/tls.mojo", 481, "1068325623c1b1c8251e6c7fac3506f33838959965f11e6fc9ab8c9faad01a99"],
    ["test/platform/__init__.mojo", 1, "f84ae3aa90945cb63937eccf8ae03dfcff4345780664bcc29da1b7590575b081"],
    ["test/platform/timers.mojo", 6, "8c2e10b8c83c3150abf1f5901113131b6fd79f8198e039b8cd39081b2570bd1a"],
];

checkNativeFiles(root, approved, remaining);
if (process.argv.includes("--publish")) {
    const folder = process.cwd();
    const prefix = relative(root, folder);
    assert(!prefix.startsWith(".."), "Run from the package being published");
    const { files } = JSON.parse(readFileSync(join(folder, "package.json"), "utf8"));
    assert(Array.isArray(files) && files.length > 0, "Explicit package contents required");
    const published = files.map(file => {
        assert(/^[a-zA-Z0-9_-][a-zA-Z0-9_.-]*(?:\/[a-zA-Z0-9_.-]+)*$/.test(file)
            && !file.split("/").some(part => part === "." || part === ".."), "Expected an exact package path");
        return join(prefix, file);
    });
    for (const [path] of remaining) {
        assert(!published.some(file => path === file || path.startsWith(file + "/")),
            "Unapproved native file in package " + path);
    }
}
