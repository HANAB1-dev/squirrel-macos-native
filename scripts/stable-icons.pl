use strict;
use warnings;
use Digest::SHA qw(sha256_hex);
# Only operate on our own Quartz output. Keep the xref byte offsets intact.
for my $path (@ARGV) {
    open my $fh, '+<:raw', $path or die "$path: $!";
    local $/;
    my $pdf = <$fh>;
    my $size = length $pdf;
    $pdf =~ s{/(?:CreationDate|ModDate)\s*\(D:[0-9Z+' -]+\)}{' ' x length($&)}ge;
    if ($pdf =~ m{/ID\s*\[\s*<([0-9a-fA-F]{32})>\s*<\1>\s*\]}) {
        my $id = $1;
        my $stable = substr(sha256_hex($pdf =~ s/\Q$id\E/0/gr), 0, 32);
        $pdf =~ s/\Q$id\E/$stable/g;
    }
    die "PDF length changed" unless length($pdf) == $size;
    seek($fh, 0, 0) or die $!;
    print {$fh} $pdf or die $!;
    close $fh or die $!;
}
