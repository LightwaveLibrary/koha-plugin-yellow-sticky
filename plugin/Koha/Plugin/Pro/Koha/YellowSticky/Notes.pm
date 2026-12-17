package Koha::Plugin::Pro::Koha::YellowSticky::Notes;

# The rules for a note, and the SQL that keeps them. Every library shares one board:
# any staff member sees every note, and any staff member can peel one off (delete it).

use Modern::Perl;
use Exporter qw(import);

our @EXPORT_OK = qw(clean_body);

our $MAX_NOTES  = 10;
our $MAX_LENGTH = 500;

# Returns the note's text ready to store, or undef with a reason ('empty' or 'too_long').
sub clean_body {
    my ($body) = @_;
    $body //= '';
    $body =~ s/\r\n?/\n/g;
    $body =~ s/[^\S\n]+$//mg;                 # trailing spaces on each line
    $body =~ s/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]//g;
    $body =~ s/^\s+|\s+$//g;
    $body =~ s/\n{3,}/\n\n/g;
    return ( undef, 'empty' )    unless length $body;
    return ( undef, 'too_long' ) if length($body) > $MAX_LENGTH;
    return ($body);
}

# Every note on the board, oldest first, with the name of whoever wrote it.
sub list {
    my ( $class, %args ) = @_;
    my $t = $args{table};
    return $args{dbh}->selectall_arrayref( qq{
        SELECT n.id, n.body, n.created_on,
               TRIM(CONCAT_WS(' ', b.firstname, b.surname)) AS created_by_name
        FROM $t n LEFT JOIN borrowers b ON b.borrowernumber = n.created_by
        ORDER BY n.id
    }, { Slice => {} } );
}

# Adds a note. Returns the new note, or undef with a reason when it can't be added.
# The board is locked while counting, so two people adding the tenth note at once
# can't make eleven.
sub add {
    my ( $class, %args ) = @_;
    my ( $dbh, $t ) = @args{qw(dbh table)};
    my ( $body, $why ) = clean_body( $args{body} );
    return ( undef, $why ) unless defined $body;

    my $note;
    $dbh->begin_work;
    my $ok = eval {
        my ($count) = $dbh->selectrow_array("SELECT COUNT(*) FROM $t FOR UPDATE");
        if ( $count >= $MAX_NOTES ) { $why = 'full'; die "full\n" }
        $dbh->do( "INSERT INTO $t (body, created_by, created_on) VALUES (?, ?, NOW())", undef, $body, $args{borrowernumber} );
        my $id = $dbh->last_insert_id( undef, undef, $t, 'id' );
        ($note) = grep { $_->{id} == $id } @{ $class->list( dbh => $dbh, table => $t ) };
        $dbh->commit;
        1;
    };
    unless ($ok) {
        my $err = $@;
        eval { $dbh->rollback };
        die $err unless $why;
        return ( undef, $why );
    }
    return ($note);
}

# Peels a note off the board for good. Returns true if there was such a note.
sub remove {
    my ( $class, %args ) = @_;
    return $args{dbh}->do( "DELETE FROM $args{table} WHERE id = ?", undef, $args{id} ) > 0;
}

1;
