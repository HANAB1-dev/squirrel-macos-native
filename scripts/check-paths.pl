use strict;
use warnings;
use File::Find;
use Digest::SHA qw(sha256_hex);

# Only the unmodified upstream binaries may contain upstream build paths.
my ($manifest, $root) = @ARGV;
open my $list, '<', $manifest or die "$manifest: $!";
my %vendor;
while (<$list>) {
    chomp;
    my ($hash, $path) = split /  /, $_, 2;
    $vendor{"$root/Contents/$path"} = $hash;
}
my $failed = 0;
find({ no_chdir => 1, wanted => sub {
    return if -l $_ || !-f $_;
    open my $fh, '<:raw', $_ or die "$_: $!";
    local $/;
    my $data = <$fh>;
    # Also catch ASCII paths embedded in UTF-16 strings.
    my $plain = $data;
    $plain =~ tr/\0//d;
    return unless $plain =~ m{/(?:Users|home)/[^/\s]+/|/(?:private/)?var/folders/};
    return if exists $vendor{$_} && sha256_hex($data) eq $vendor{$_};
    warn "FAIL: local path in " . substr($_, length($root) + 1) . "\n";
    $failed = 1;
}}, $root);
exit $failed;
