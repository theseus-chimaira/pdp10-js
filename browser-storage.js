/* Explicit writable sessions. A failed acquisition must not boot the CPU. */
function startBrowserEmulator() {
    "use strict";
    var release = function() { return true; };
    panicShutdown = function(error) {
        clearInterval(clockTimer);
        console.error(error.stack);
        var released = release();
        alert(error.message + (released ?
            "\nEmulator stopped. Reload the page to restart." :
            "\nEmulator stopped, but disk session release failed. Retry Close writable session."));
    };
    if (!new URLSearchParams(location.search).has("writable")) {
        setTimeout(main, 50);
        return;
    }
    var token = Array.from(crypto.getRandomValues(new Uint8Array(32)),
        function (byte) { return byte.toString(16).padStart(2, "0"); }).join("");
    function request(query, data) {
        try {
            var xhr = new XMLHttpRequest();
            xhr.open("POST", "/ki10/cgi-bin/disk?" + query, false);
            xhr.setRequestHeader("X-PDP10-Session", token);
            xhr.send(data);
            return xhr.status === 200;
        } catch (error) {
            console.error("Disk storage request failed", error);
            return false;
        }
    }
    if (!request("acquire", null)) {
        alert("Cannot reserve writable disk images. Emulator not started.");
        return;
    }
    diskBlockWriter = function (name, offset, data) {
        var match = /^dpa([0-7])\.dsk$/.exec(name);
        return !panicError && !!match && request(match[1] + ":" + offset, data);
    };
    // Explicit shutdown avoids relying on synchronous requests during unload.
    var stop = document.createElement("button");
    stop.textContent = "Close writable session";
    release = function () {
        if (!request("release", null)) return false;
        diskBlockWriter = null; // No more writes after releasing the session.
        release = function() { return true; };
        stop.disabled = true;
        return true;
    };
    stop.onclick = function () {
        if (release()) location.replace(location.pathname);
        else alert("Cannot release writable session.");
    };
    document.body.insertBefore(stop, document.body.firstChild);
    setTimeout(main, 50);
}
