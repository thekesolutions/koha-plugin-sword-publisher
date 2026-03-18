package SWORD::Publisher::Target;

use Modern::Perl;

no warnings 'redefine';

use base qw(Koha::Object);

sub _type {
    return 'KohaPluginComThekeSwordpublisherTarget';
}

1;
