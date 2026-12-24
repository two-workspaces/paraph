#!/usr/bin/perl
# railway-log: pass Paraph's JSON log on, with the text where Railway looks for it.
# Paraph writes {"level":…,"fields":{"message":"…",…}}; Railway shows only a top-level "message",
# so its log view would be empty lines. The reason for a failed start also goes to the file $ERR.
use strict;
use warnings;
$| = 1;
# Loro, the library under the editor, prints its block sizes to stderr on every save of a long document:
# hundreds of lines a second, enough for Railway to drop real messages.
my $noise = qr/^(?:Diagnosing EncodedBlock:|  (?:header|change_meta|cids:|keys:|positions:|ops:|delete_id_starts:|values:) ?\d+ bytes)\s*$/;
my $string = qr/"(?:[^"\\]|\\.)*"/;
while (my $line = <STDIN>) {
    next if $line =~ $noise;
    if ($line =~ /"message":"paraph server failed"/ && open my $file, '>', $ENV{ERR}) {
        print $file ($line =~ /"error":"((?:[^"\\]|\\.)*)"/ ? $1 : 'the deploy logs have the details');
        close $file;
    }
    # The error text belongs in the visible line too.
    if ($line =~ s/"fields":\{"message":($string),?/"fields":{/) {
        my $message = $1;
        if ($line =~ /"error":($string)/) { my $error = $1; $message = substr($message, 0, -1) . ': ' . substr($error, 1) }
        $line =~ s/^\{/{"message":$message,/;
    }
    print $line;
}
