// Service worker: adds Cross-Origin-Isolation headers so SharedArrayBuffer
// (Godot threads) works on hosts that can't set them (GitHub Pages).
// Registered from a Blob URL by the custom HTML shell, scope = site root.

self.addEventListener('install', function () {
	self.skipWaiting();
});

self.addEventListener('activate', function (event) {
	event.waitUntil(self.clients.claim());
});

self.addEventListener('fetch', function (event) {
	event.respondWith(
		fetch(event.request).then(function (response) {
			const headers = new Headers(response.headers);
			headers.set('Cross-Origin-Opener-Policy', 'same-origin');
			headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
			return new Response(response.body, {
				status: response.status,
				statusText: response.statusText,
				headers: headers,
			});
		})
	);
});