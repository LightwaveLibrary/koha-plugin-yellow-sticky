package Koha::Plugin::Pro::Koha::YellowSticky::Notes;

# The rules for a note, and the SQL that keeps them. Every library shares one board:
# any staff member sees every note, and any staff member can peel one off (delete it).

use Modern::Perl;
use Exporter qw(import);
use JSON ();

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

# A note from another plugin can have a first and a last day.
my $UP = '(n.starts_on IS NULL OR n.starts_on <= CURDATE()) AND (n.ends_on IS NULL OR n.ends_on >= CURDATE())';

# Every note on the board, oldest first, with the name of whoever wrote it.
sub list {
    my ( $class, %args ) = @_;
    my $t = $args{table};
    my $notes = $args{dbh}->selectall_arrayref( qq{
        SELECT n.id, n.body, n.created_on, n.texts, n.news_ids, n.news_url,
               COALESCE(n.source, TRIM(CONCAT_WS(' ', b.firstname, b.surname))) AS created_by_name
        FROM $t n LEFT JOIN borrowers b ON b.borrowernumber = n.created_by
        WHERE $UP
        ORDER BY GREATEST(COALESCE(n.starts_on, n.created_on), n.created_on), n.id
    }, { Slice => {} } );
    for my $n (@$notes) {
        my $texts = delete $n->{texts};
        $n->{texts} = eval { JSON->new->decode($texts) } if $texts;
        $n->{news_ids} = [ map { $_ + 0 } split /,/, $n->{news_ids} ] if defined $n->{news_ids};
        delete @$n{ grep { !defined $n->{$_} } qw(texts news_ids news_url) };
    }
    return $notes;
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
        my ($count) = $dbh->selectrow_array("SELECT COUNT(*) FROM $t n WHERE $UP FOR UPDATE");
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

# Puts up a note from another plugin, or changes the one it put up before under the same ref.
# Returns its id, or undef with a reason. See stick() in YellowSticky.pm for what $note holds.
sub stick {
    my ( $class, %args ) = @_;
    my ( $dbh, $t, $note ) = @args{qw(dbh table note)};
    my $ref = $note->{ref} // '';
    return ( undef, 'bad_ref' ) unless $ref =~ /\A[\x21-\x7E]{1,80}\z/ && length( $note->{source} // '' );
    my ( $body, $why ) = clean_body( $note->{body} );
    return ( undef, $why ) unless defined $body;

    my $title = sub { my $s = $_[0] // ''; $s =~ s/\s+/ /g; substr $s, 0, 250 };
    my %texts = ( default => { title => $title->( $note->{title} ) } );
    for my $lang ( keys %{ $note->{texts} || {} } ) {
        my ($b) = clean_body( $note->{texts}{$lang}{body} );
        $texts{ lc $lang } = { title => $title->( $note->{texts}{$lang}{title} ), ( defined $b ? ( body => $b ) : () ) };
    }
    my $url = $note->{news_url} // '';
    $url = undef unless $url =~ m{\Ahttps?://[^\s"<>]{1,490}\z}i;
    my $day = sub { ( $_[0] // '' ) =~ /\A\d{4}-\d\d-\d\d\z/ ? $_[0] : undef };
    my %row = (
        source  => substr( $note->{source}, 0, 40 ), body => $body, texts => JSON->new->canonical->encode( \%texts ),
        news_ids => join( ',', grep { /\A\d+\z/ } @{ $note->{news_ids} || [] } ) || undef,
        news_url => $url, starts_on => $day->( $note->{starts_on} ), ends_on => $day->( $note->{ends_on} ),
    );
    my @cols = sort keys %row;

    # Notes whose last day is long past.
    $dbh->do("DELETE FROM $t WHERE ends_on < CURDATE() - INTERVAL 60 DAY");

    my $id;
    $dbh->begin_work;
    my $ok = eval {
        # Counted first: it locks the board, as add() does. Notes still to come count too.
        my ($count) = $dbh->selectrow_array("SELECT COUNT(*) FROM $t WHERE ends_on IS NULL OR ends_on >= CURDATE() FOR UPDATE");
        ($id) = $dbh->selectrow_array( "SELECT id FROM $t WHERE ref = ?", undef, $ref );
        if ($id) {
            $dbh->do( "UPDATE $t SET " . join( ', ', map { "$_ = ?" } @cols ) . ' WHERE id = ?', undef, @row{@cols}, $id );
        } else {
            if ( $count >= $MAX_NOTES ) { $why = 'full'; die "full\n" }
            $dbh->do( "INSERT INTO $t (ref, created_on, " . join( ', ', @cols ) . ') VALUES (?, NOW()' . ', ?' x @cols . ')', undef, $ref, @row{@cols} );
            $id = $dbh->last_insert_id( undef, undef, $t, 'id' );
        }
        $dbh->commit;
        1;
    };
    unless ($ok) {
        my $err = $@;
        eval { $dbh->rollback };
        die $err unless $why;
        return ( undef, $why );
    }
    return ($id);
}

# Peels a note off the board for good. Returns true if there was such a note.
sub remove {
    my ( $class, %args ) = @_;
    return $args{dbh}->do( "DELETE FROM $args{table} WHERE id = ?", undef, $args{id} ) > 0;
}

1;
