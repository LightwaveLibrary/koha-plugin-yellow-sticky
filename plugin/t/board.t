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

ok $plugin->uninstall, 'uninstall';
ok !@{ $dbh->selectall_arrayref("SHOW TABLES LIKE '$t'") }, 'table gone';
$dbh->do('DROP TABLE IF EXISTS borrowers');

done_testing;
