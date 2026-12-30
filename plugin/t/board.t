#!/usr/bin/perl
# The board against a real database: install, add, the 10-note limit, remove, upgrade.
#
# It needs a real MariaDB/MySQL, because the plugin's SQL is MySQL's. Give it one with
#   YELLOWSTICKY_TEST_DSN='dbi:mysql:database=koha_test;host=127.0.0.1' \
#   YELLOWSTICKY_TEST_USER=root YELLOWSTICKY_TEST_PASS=test prove -I. -It/lib t/board.t
# Without YELLOWSTICKY_TEST_DSN it is skipped. CI runs it against a MariaDB service.
use strict;
use warnings;
use utf8;
use Test::More;

BEGIN {
    plan skip_all => 'set YELLOWSTICKY_TEST_DSN to a scratch MariaDB/MySQL database' unless $ENV{YELLOWSTICKY_TEST_DSN};
    eval { require DBI; 1 } or plan skip_all => 'DBI is not installed';
    for my $m (qw(C4::Context Koha::Plugins::Base)) {
        ( my $f = "$m.pm" ) =~ s{::}{/}g;
        $INC{$f} = __FILE__;
    }
}

my $dbh = DBI->connect( $ENV{YELLOWSTICKY_TEST_DSN}, $ENV{YELLOWSTICKY_TEST_USER}, $ENV{YELLOWSTICKY_TEST_PASS},
    { RaiseError => 1, PrintError => 0, AutoCommit => 1, mysql_enable_utf8mb4 => 1 } )
    or BAIL_OUT('cannot connect');

package C4::Context { sub dbh { $dbh } }
package Koha::Plugins::Base {
    sub new { bless {}, shift }
    sub get_qualified_table_name { 'koha_plugin_pro_koha_yellowsticky_' . $_[1] }
}
package main;

use Koha::Plugin::Pro::Koha::YellowSticky;
use Koha::Plugin::Pro::Koha::YellowSticky::Notes;
my $N      = 'Koha::Plugin::Pro::Koha::YellowSticky::Notes';
my $plugin = Koha::Plugin::Pro::Koha::YellowSticky->new;
my $t      = $plugin->notes_table;

$dbh->do("DROP TABLE IF EXISTS $t");
$dbh->do('DROP TABLE IF EXISTS borrowers');
$dbh->do('CREATE TABLE borrowers (borrowernumber INT PRIMARY KEY, firstname VARCHAR(50), surname VARCHAR(50))');
$dbh->do(q{INSERT INTO borrowers VALUES (7, 'Maria', 'López'), (8, NULL, 'Patel')});

ok $plugin->install, 'install';
my %db = ( dbh => $dbh, table => $t );

my ($first) = $N->add( %db, body => "  Book drop key ☕\r\nis in the drawer ", borrowernumber => 7 );
is $first->{body}, "Book drop key ☕\nis in the drawer", 'stored clean';
is $first->{created_by_name}, 'Maria López', 'with who wrote it';
like $first->{created_on}, qr/^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$/;

my ($second) = $N->add( %db, body => 'Second', borrowernumber => 8 );
is $second->{created_by_name}, 'Patel', 'a missing first name is fine';
my ($nobody) = $N->add( %db, body => 'From the API with no user' );
is $nobody->{created_by_name}, '', 'and so is no user';

is_deeply [ $N->add( %db, body => '   ' ) ], [ undef, 'empty' ], 'empty notes are refused';
$N->add( %db, body => "Note $_" ) for 4 .. 10;
is scalar @{ $N->list(%db) }, 10, 'ten on the board';
is_deeply [ $N->add( %db, body => 'Eleventh' ) ], [ undef, 'full' ], 'the eleventh is refused';
ok !$dbh->{BegunWork}, 'no transaction left open';

is_deeply [ ( map { $_->{body} } @{ $N->list(%db) } )[ 0 .. 1 ] ], [ $first->{body}, 'Second' ], 'oldest first';

ok $N->remove( %db, id => $first->{id} ), 'peeled off';
ok !$N->remove( %db, id => $first->{id} ), 'only once';
is scalar @{ $N->list(%db) }, 9;
ok scalar $N->add( %db, body => 'Room again' ), 'room for one more';

ok $plugin->upgrade, 'upgrade';
is scalar @{ $N->list(%db) }, 10, 'upgrading keeps the notes';

# Notes from other plugins, on a table that version 0.3.0 made.
$dbh->do("DROP TABLE $t");
$dbh->do("CREATE TABLE $t (id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, body TEXT NOT NULL, created_by INT NULL, created_on DATETIME NOT NULL) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
$dbh->do("INSERT INTO $t (body, created_by, created_on) VALUES ('Old note', 7, NOW())");
ok $plugin->upgrade && $plugin->upgrade, 'upgrade from 0.3.0, twice';
is $N->list(%db)->[0]{body}, 'Old note', 'its note is still there';
my %note = ( source => 'Koha Shout', ref => 'shout:1', body => 'Été ☕', title => "Summer\n reading", texts => { 'es-ES' => { body => 'Verano', title => 'Lectura' } }, news_ids => [ 12, 13 ], news_url => 'https://x.example/?news_id=12' );
my ($id) = $plugin->stick( {%note} );
my $n = $N->list(%db)->[1];
is $n->{created_by_name}, 'Koha Shout', 'says who it is from';
is_deeply $n->{texts}, { default => { title => 'Summer reading' }, 'es-es' => { body => 'Verano', title => 'Lectura' } }, 'translations';
is_deeply [ $n->{news_url}, $n->{news_ids} ], [ @note{qw(news_url news_ids)} ], 'where the news is';
is_deeply [ $plugin->stick( { %note, body => 'Changed' } ) ], [$id], 'the same ref changes the same note';
is scalar @{ $N->list(%db) }, 2;
$plugin->stick( { %note, news_url => 'javascript:alert(1)' } );
ok !exists $N->list(%db)->[1]{news_url}, 'only web addresses';
$plugin->stick( { %note, starts_on => '2999-01-01' } );
is scalar @{ $N->list(%db) }, 1, 'not up before its first day';
$plugin->stick( { %note, ends_on => '2020-01-01' } );
is scalar @{ $N->list(%db) }, 1, 'nor after its last';
($id) = $plugin->stick( {%note} );
ok $plugin->sticks('shout:1'), 'on the board';
$N->remove( %db, id => $id );
ok !$plugin->sticks('shout:1'), 'someone peeled it off';
$plugin->stick( { %note, ref => "shout:$_" } ) for 2 .. 10;
is_deeply [ $plugin->stick( {%note} ) ], [ undef, 'full' ], 'a full board stays full';
is_deeply [ $plugin->stick( { %note, ref => 'shout:2', body => 'ok' } ) ], [ $N->list(%db)->[1]{id} ], 'but a note already up can change';
ok $plugin->unstick('shout:2') && !$plugin->unstick('shout:2'), 'taken down once';
is_deeply [ $plugin->stick( { %note, ref => '' } ) ], [ undef, 'bad_ref' ];
is_deeply [ $plugin->stick( { %note, body => ' ' } ) ], [ undef, 'empty' ];
ok !$dbh->{BegunWork}, 'no transaction left open';

ok $plugin->uninstall, 'uninstall';
ok !@{ $dbh->selectall_arrayref("SHOW TABLES LIKE '$t'") }, 'table gone';
$dbh->do('DROP TABLE IF EXISTS borrowers');

done_testing;
