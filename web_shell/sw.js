// Service worker: adds Cross-Origin-Isolation headers so SharedArrayBuffer
// (Godot threads) works on hosts that can't set them (GitHub Pages).
// Registered from sw.js (a real same-origin file); scope = site root.

self.addEventListener('install', function () {
	self.skipWaiting();
});

self.addEventListener('activate', function (event) {
	event.waitUntil(self.clients.claim());
});

self.addEventListener('fetch', function (event) {
	event.respondWith(
		fetch(event.request, { cache: 'reload' }).then(function (response) {
			// Only rewrite same-origin responses; pass cross-origin through.
			const url = new URL(event.request.url);
			if (url.origin !== self.location.origin) {
				return response;
			}
			const headers = new Headers(response.headers);
			headers.set('Cross-Origin-Opener-Policy', 'same-origin');
			headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
			// A rewritten response must be rebuildable; strip anything that
			// would make the Response constructor throw.
			return new Response(response.body, {
				status: response.status,
				statusText: response.statusText,
				headers: headers,
			});
		}).catch(function () {
			// Network failure: let the browser handle it normally.
			return fetch(event.request);
		})
	);
});