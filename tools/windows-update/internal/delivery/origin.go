// Package delivery keeps existing installations online during the domain transition.
package delivery

import "net/http"

const Host = "moterrain.ru"
const Origin = "https://" + Host
const legacy = "apex.138-124-99-171.sslip.io"

// Transport retries only failed, anonymous release reads on our original HTTPS
// server. Responses, including redirects and corrupt signatures, never trigger
// failover. Both clients still verify the same signed channel and file hashes.
type Transport struct{ Primary http.RoundTripper }

func (t Transport) RoundTrip(req *http.Request) (*http.Response, error) {
	res, err := t.Primary.RoundTrip(req)
	if err == nil || req.Context().Err() != nil || req.URL.Host != Host || req.URL.Scheme != "https" ||
		req.Method != http.MethodGet || req.Body != nil || req.URL.User != nil ||
		req.Header.Get("Authorization") != "" || req.Header.Get("Cookie") != "" {
		return res, err
	}
	backup := req.Clone(req.Context())
	backup.URL.Host, backup.Host = legacy, legacy
	return t.Primary.RoundTrip(backup)
}
