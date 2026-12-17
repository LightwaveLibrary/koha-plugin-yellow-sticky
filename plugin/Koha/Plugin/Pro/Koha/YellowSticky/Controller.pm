package Koha::Plugin::Pro::Koha::YellowSticky::Controller;

# The REST endpoints under /api/v1/contrib/yellowsticky. Koha checks the staff member is
# logged in with the "catalogue" permission (see openapi.json) before any of these run.

use Modern::Perl;
use Mojo::Base 'Mojolicious::Controller';

use C4::Context;
use Koha::Plugin::Pro::Koha::YellowSticky;
use Koha::Plugin::Pro::Koha::YellowSticky::Notes;

my $NOTES = 'Koha::Plugin::Pro::Koha::YellowSticky::Notes';

sub _table {
    return Koha::Plugin::Pro::Koha::YellowSticky->new->notes_table;
}

my %ERROR = (
    empty    => [ 400, 'The note is empty.' ],
    too_long => [ 400, "A note can be at most $Koha::Plugin::Pro::Koha::YellowSticky::Notes::MAX_LENGTH characters." ],
    full     => [ 409, "There are already $Koha::Plugin::Pro::Koha::YellowSticky::Notes::MAX_NOTES notes. Read and remove one first." ],
);

sub list {
    my $c = shift->openapi->valid_input or return;
    my $notes = $NOTES->list( dbh => C4::Context->dbh, table => _table() );
    return $c->render( status => 200, openapi => $notes );
}

sub add {
    my $c = shift->openapi->valid_input or return;
    my $body = $c->req->json // {};
    my $user = $c->stash('koha.user');
    my ( $note, $why ) = $NOTES->add(
        dbh            => C4::Context->dbh,
        table          => _table(),
        body           => $body->{body},
        borrowernumber => $user ? $user->borrowernumber : undef,
    );
    if ( !$note ) {
        my ( $status, $msg ) = @{ $ERROR{$why} };
        return $c->render( status => $status, openapi => { error => $msg, code => $why } );
    }
    return $c->render( status => 201, openapi => $note );
}

sub remove {
    my $c  = shift->openapi->valid_input or return;
    my $id = $c->param('note_id');
    $NOTES->remove( dbh => C4::Context->dbh, table => _table(), id => $id );
    # Someone else may have peeled it off first: either way it is gone now.
    return $c->render( status => 204, openapi => q{} );
}

1;
