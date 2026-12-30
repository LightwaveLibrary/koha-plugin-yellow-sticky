package Koha::Plugin::Pro::Koha::YellowSticky;

use Modern::Perl;
use base qw(Koha::Plugins::Base);

use C4::Context;
use JSON qw(decode_json);

use Koha::Plugin::Pro::Koha::YellowSticky::Notes;
use Koha::Plugin::Pro::Koha::YellowSticky::I18N;

our $VERSION = '0.4.0';

our $metadata = {
    name            => 'Koha Yellow Sticky',
    author          => 'Koha Yellow Sticky contributors',
    date_authored   => '2026-12-17',
    date_updated    => '2026-12-29',
    minimum_version => '24.05.00.000',
    maximum_version => undef,
    version         => $VERSION,
    description     => 'Yellow sticky notes for the staff home page: add a note from the main menu, '
        . 'and it sticks to the top right corner for everyone until someone reads it and peels it off.',
};

sub new {
    my ( $class, $args ) = @_;
    $args->{metadata} = $metadata;
    $args->{metadata}->{class} = $class;
    return $class->SUPER::new($args);
}

# ---------------------------------------------------------------- staff interface

# Koha prints this at the bottom of every staff page. The script itself checks that it is on
# the staff home page (body#main_intranet-main) and does nothing anywhere else.
my %ASSET;

sub _asset {
    my ( $self, $file ) = @_;
    return $ASSET{$file} //= $self->mbf_read($file);
}

sub intranet_js {
    my ($self) = @_;
    my $setup = JSON->new->canonical->encode( {
        api        => '/api/v1/contrib/' . $self->api_namespace . '/notes',
        max        => 0 + $Koha::Plugin::Pro::Koha::YellowSticky::Notes::MAX_NOTES,
        max_length => 0 + $Koha::Plugin::Pro::Koha::YellowSticky::Notes::MAX_LENGTH,
        css        => $self->_asset('sticky.css'),
        i18n       => _catalogues(),
    } );
    my $js = $self->_asset('sticky.js');
    # Keep a "</script>" inside the text from ending the tag early.
    s{</}{<\\/}g for $setup;
    s{</script}{<\\/script}gi for $js;
    return qq{<script>\nwindow.YellowStickySetup = $setup;\n$js\n</script>};
}

# Every shipped language, each already filled in with English where it has gaps. The script
# picks one from the page's <html lang>, which Koha sets to the staff member's language.
my $CATALOGUES;
sub _catalogues {
    return $CATALOGUES //= {
        map { $_->{code} => Koha::Plugin::Pro::Koha::YellowSticky::I18N->new( $_->{code} )->table }
            @{ Koha::Plugin::Pro::Koha::YellowSticky::I18N::languages() }
    };
}

# ---------------------------------------------------------------- REST API

sub api_namespace { return 'yellowsticky' }

sub api_routes {
    my ($self) = @_;
    return decode_json( $self->mbf_read('openapi.json') );
}

# ---------------------------------------------------------------- storage

sub notes_table {
    my ($self) = @_;
    return $self->get_qualified_table_name('notes');
}

# Creates or brings the plugin's table up to date. Safe to run any number of times: it only
# creates what is missing and never drops, empties or rewrites anything.
sub _ensure_schema {
    my ($self) = @_;
    my $notes = $self->notes_table;
    C4::Context->dbh->do(qq{
        CREATE TABLE IF NOT EXISTS $notes (
            id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
            body TEXT NOT NULL,
            created_by INT NULL,
            created_on DATETIME NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    });

    # Version 0.4.0: what a note from another plugin carries (see stick, below).
    my $dbh = C4::Context->dbh;
    my %has = map { $_->[0] => 1 } @{ $dbh->selectall_arrayref("SHOW COLUMNS FROM $notes") };
    my @new = (
        [ source    => 'VARCHAR(40) NULL' ],      # who it is from, shown instead of a person
        [ ref       => 'VARCHAR(80) NULL UNIQUE' ],    # the other plugin's own name for the note
        [ texts     => 'TEXT NULL' ],             # JSON: translations and the name of its news item
        [ news_ids  => 'TEXT NULL' ],             # comma-separated
        [ news_url  => 'VARCHAR(500) NULL' ],
        [ starts_on => 'DATE NULL' ],
        [ ends_on   => 'DATE NULL' ],             # its last day on the board
    );
    $dbh->do("ALTER TABLE $notes ADD COLUMN `$_->[0]` $_->[1]") for grep { !$has{ $_->[0] } } @new;
    return 1;
}

# ---------------------------------------------------------------- notes from other plugins
#
# Another Koha plugin on the same server can put a note on the board and take it down again:
#
#   my $board = Koha::Plugin::Pro::Koha::YellowSticky->new;
#   my ( $id, $why ) = $board->stick( {
#       source    => 'Koha Shout',              # shown as who it is from
#       ref       => 'shout:0a1b...',           # yours to choose; the same ref changes the same note
#       body      => 'Summer reading starts Friday!',
#       # all of these are optional
#       title     => 'Summer reading',          # the news item it points to
#       texts     => { es => { body => '...', title => '...' } },
#       news_ids  => [12],                      # additional_contents.id, one for each branch's copy
#       news_url  => 'https://...',             # where to read it when it isn't on this page
#       starts_on => '2027-06-01', ends_on => '2027-06-30',
#   } );
#   $board->sticks('shout:0a1b...');            # is it still there, or did someone peel it off?
#   $board->unstick('shout:0a1b...');
#
# $why is empty, too_long, full or bad_ref. Check $board->can('stick') first.

sub stick {
    my ( $self, $note ) = @_;
    return Koha::Plugin::Pro::Koha::YellowSticky::Notes->stick( dbh => C4::Context->dbh, table => $self->notes_table, note => $note );
}

sub sticks {
    my ( $self, $ref ) = @_;
    return scalar C4::Context->dbh->selectrow_array( 'SELECT COUNT(*) FROM ' . $self->notes_table . ' WHERE ref = ?', undef, $ref );
}

sub unstick {
    my ( $self, $ref ) = @_;
    return C4::Context->dbh->do( 'DELETE FROM ' . $self->notes_table . ' WHERE ref = ?', undef, $ref ) > 0;
}

sub install {
    my ( $self, $args ) = @_;
    return $self->_ensure_schema;
}

# Koha runs this (instead of install) when a newer .kpz is uploaded over an installed plugin.
# Notes on the board are kept.
sub upgrade {
    my ( $self, $args ) = @_;
    return $self->_ensure_schema;
}

sub uninstall {
    my ( $self, $args ) = @_;
    C4::Context->dbh->do( 'DROP TABLE IF EXISTS ' . $self->notes_table );
    return 1;
}

1;
