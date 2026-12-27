/* eslint-disable no-restricted-globals, no-console */
/* globals clients */
// Midyaf, 23 Dec 2026: the text of the message under the title; a tap opens the chat in the window that is already open, always on our own address.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', event => event.waitUntil(clients.claim()));
self.addEventListener('push', event => {
  let notification = event.data && event.data.json();

  event.waitUntil(
    self.registration.showNotification(notification.title, {
      body: notification.body || '',
      tag: notification.tag,
      icon: '/android-icon-192x192.png', // Midyaf: our icon, not the browser's or Chatwoot's
      badge: '/notification-badge.png',
      data: {
        url: notification.url,
      },
    })
  );
});

self.addEventListener('notificationclick', event => {
  event.notification.close();
  const asked = new URL(event.notification.data.url, self.location.origin);
  const path = asked.pathname + asked.search;
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
      const open = list.filter(client => new URL(client.url).pathname.startsWith('/app/accounts/'));
      const target = open.find(client => new URL(client.url).pathname === asked.pathname) || open.find(client => client.focused) || open[0];
      if (!target) return clients.openWindow(self.location.origin + path);
      target.postMessage({ sbOpen: path });
      return target.focus();
    })
  );
});
