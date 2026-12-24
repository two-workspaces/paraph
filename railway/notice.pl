#!/usr/bin/perl
# railway-notice TITLE BODY: serve a page on $PORT that says why Paraph isn't running.
# GET answers 200, so Railway's health check passes and the service doesn't restart in a loop.
# The API (except the health path) and /mcp answer 503, so no client takes the page for Paraph.
use strict;
use warnings;
use Socket;
$SIG{CHLD} = 'IGNORE';
$SIG{TERM} = $SIG{INT} = sub { exit 0 };
my ($title, $body) = @ARGV;
for ($title, $body) { s/&/&amp;/g; s/</&lt;/g; s/>/&gt;/g }
my $page = <<"HTML";
<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="refresh" content="30">
<title>Paraph is not running</title>
<style>body{font:16px/1.5 system-ui,sans-serif;max-width:42rem;margin:4rem auto;padding:0 1rem;color:#222;overflow-wrap:break-word}h1{font-size:1.4rem}footer{color:#666}</style></head>
<body><h1>$title</h1><p>$body</p>
<footer>Paraph is not running. Your documents and the volume are untouched. Variables are in the service's Variables tab on Railway, and changing one redeploys the service. This page reloads every 30 seconds.</footer>
</body></html>
HTML
socket(my $server, PF_INET, SOCK_STREAM, 6) or die "socket: $!";
setsockopt($server, SOL_SOCKET, SO_REUSEADDR, 1);
for my $try (1 .. 20) {
    last if bind($server, sockaddr_in($ENV{PORT} || 8080, INADDR_ANY));
    die "bind: $!" if $try == 20;
    sleep 1;
}
listen($server, 64) or die "listen: $!";
while (1) {
    accept(my $client, $server) or next;
    my $pid = fork;
    if ($pid || !defined $pid) { close $client; next }
    alarm 10;
    $SIG{ALRM} = 'DEFAULT';
    my $request = '';
    while ($request !~ /\r?\n\r?\n/ && length($request) < 16384) { sysread($client, $request, 4096, length $request) or last }
    my ($method, $path) = $request =~ m{^([A-Z]+) ([^ ?]*)};
    $method ||= ''; $path ||= '/';
    my $ok = $method =~ /^(?:GET|HEAD)$/ && ($path eq '/api/v1/health' || $path !~ m{^/(?:api|mcp)(?:/|$)});
    my $head = 'HTTP/1.1 ' . ($ok ? '200 OK' : '503 Service Unavailable') . "\r\nContent-Type: text/html; charset=utf-8\r\n"
        . 'Content-Length: ' . length($page) . "\r\nCache-Control: no-store\r\nRetry-After: 30\r\nConnection: close\r\n\r\n";
    my $out = $head . ($method eq 'HEAD' ? '' : $page);
    while (length $out) { my $n = syswrite($client, $out) or last; substr($out, 0, $n) = '' }
    shutdown($client, 1);
    1 while sysread($client, my $rest, 65536);
    exit 0;
}
