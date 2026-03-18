package SWORD::Publisher::Targets;

use Modern::Perl;

no warnings 'redefine';

use SWORD::Publisher::Target;

use base qw(Koha::Objects);

sub _type {
    return 'KohaPluginComThekeSwordpublisherTarget';
}

sub object_class {
    return 'SWORD::Publisher::Target';
}

1;
