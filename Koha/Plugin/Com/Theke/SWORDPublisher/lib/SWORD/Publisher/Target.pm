package SWORD::Publisher::Target;

use Modern::Perl;

no warnings 'redefine';

use Koha::Encryption;

use SWORD::Publisher::Client;

use base qw(Koha::Object);

sub client {
    my ($self) = @_;

    unless ( $self->{_client} ) {
        my $pw = $self->password // '';
        if ( $pw =~ s/^\[ENCRYPTED\]// ) {
            $pw = Koha::Encryption->new->decrypt_hex($pw);
        }

        $self->{_client} = SWORD::Publisher::Client->new(
            username => $self->username,
            password => $pw,
        );
    }

    return $self->{_client};
}

sub _type {
    return 'KohaPluginComThekeSwordpublisherTarget';
}

1;
