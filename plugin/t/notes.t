#!/usr/bin/perl
# Tests for the note rules, the REST spec and the script Koha puts on the page.
# Run from plugin/: prove -I. -It/lib t/
use strict;
use warnings;
use utf8;
use Test::More;
use JSON qw(decode_json);
use FindBin;

BEGIN {
    # Koha modules the plugin uses but these tests never call.
    for my $m (qw(C4::Context Koha::Plugins::Base Mojo::Base)) {
        ( my $f = "$m.pm" ) =~ s{::}{/}g;
        $INC{$f} = __FILE__;
    }
}
package Koha::Plugins::Base { sub new { bless {}, shift } }
package Mojo::Base { sub import {} }
package main;

use Koha::Plugin::Pro::Koha::YellowSticky;
use Koha::Plugin::Pro::Koha::YellowSticky::Notes qw(clean_body);
use Koha::Plugin::Pro::Koha::YellowSticky::Controller;

my $DIR = "$FindBin::Bin/../Koha/Plugin/Pro/Koha/YellowSticky";
sub slurp { open my $fh, '<:raw', shift or die $!; local $/; <$fh> }

subtest 'cleaning a note' => sub {
    is_deeply [ clean_body("  Hello  ") ], ['Hello'], 'trims';
    is_deeply [ clean_body("a\r\nb\rc") ], ["a\nb\nc"], 'Windows and old Mac line breaks';
    is_deeply [ clean_body("a\n\n\n\n\nb") ], ["a\n\nb"], 'at most one blank line';
    is_deeply [ clean_body("a   \nb") ], ["a\nb"], 'trailing spaces on a line';
    is_deeply [ clean_body("bell\x07") ], ['bell'], 'control characters';
    is_deeply [ clean_body('café ☕') ], ['café ☕'], 'keeps accents and emoji';
    is_deeply [ clean_body(undef) ], [ undef, 'empty' ];
    is_deeply [ clean_body(" \n\t ") ], [ undef, 'empty' ];
    is_deeply [ clean_body( 'x' x 500 ) ], [ 'x' x 500 ], '500 is fine';
    is_deeply [ clean_body( 'x' x 501 ) ], [ undef, 'too_long' ];
    is_deeply [ clean_body( ( ' ' x 50 ) . ( 'x' x 500 ) ) ], [ 'x' x 500 ], 'counts after trimming';
};

subtest 'REST spec' => sub {
    my $spec = decode_json( slurp("$DIR/openapi.json") );
    is_deeply [ sort keys %$spec ], [ '/notes', '/notes/{note_id}' ];
    my @ops = ( $spec->{'/notes'}{get}, $spec->{'/notes'}{post}, $spec->{'/notes/{note_id}'}{delete} );
    for my $op (@ops) {
        my ( $class, $method ) = $op->{'x-mojo-to'} =~ /^(.+)#(\w+)$/;
        ok( "Koha::Plugin::$class"->can($method), "$op->{operationId} goes to $class#$method" );
        is_deeply $op->{'x-koha-authorization'}, { permissions => { catalogue => '1' } }, 'any staff member';
    }
    unlike slurp("$DIR/openapi.json"), qr/\$ref/, 'no references to definitions Koha does not have';
};

subtest 'the script on the page' => sub {
    no warnings qw(redefine once);
    local *Koha::Plugin::Pro::Koha::YellowSticky::mbf_read = sub {
        my ( $self, $f ) = @_;
        return $f eq 'sticky.css' ? "a::after { content: '</style></script>' }" : slurp("$DIR/$f");
    };
    my $html = Koha::Plugin::Pro::Koha::YellowSticky->new->intranet_js;
    like $html, qr{^<script>}, 'starts a script';
    my @ends = $html =~ m{</script}gi;
    is scalar @ends, 1, 'only one </script>, at the end';
    like $html, qr{"api":"/api/v1/contrib/yellowsticky/notes"}, 'tells the script where the API is';
    like $html, qr{"max":10\b}, "and the limit, as a number";
    like $html, qr{"max_length":500\b}, "and the length, as a number";
    like $html, qr{"i18n":\{"cy":\{}, 'and every language';
    my ($setup) = $html =~ /^window\.YellowStickySetup = (.*);$/m;
    my $cfg = JSON->new->decode($setup);
    is $cfg->{i18n}{es}{cancel}, 'Cancelar', 'translated';
    is $cfg->{i18n}{es}{note_label}, 'Nota adhesiva: {text}', 'as characters, not bytes';
    like $html, qr{main_intranet-main}, 'the script checks it is on the home page';
};

subtest 'the script and styles are plain ASCII' => sub {
    # Koha joins them into a page of characters, so any other byte would come out garbled.
    # Text with accents belongs in the i18n catalogues.
    for my $f (qw(sticky.js sticky.css)) {
        unlike slurp("$DIR/$f"), qr/[^\x00-\x7F]/, $f;
    }
};

subtest 'version' => sub {
    like $Koha::Plugin::Pro::Koha::YellowSticky::VERSION, qr/^\d+\.\d+\.\d+$/;
    is $Koha::Plugin::Pro::Koha::YellowSticky::metadata->{version}, $Koha::Plugin::Pro::Koha::YellowSticky::VERSION;
};

done_testing;
