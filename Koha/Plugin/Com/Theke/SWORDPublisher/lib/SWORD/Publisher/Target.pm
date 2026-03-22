package SWORD::Publisher::Target;

# Copyright 2026 Theke Solutions
#
# This file is part of koha-plugin-sword-publisher.
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

use Modern::Perl;

use Koha::Encryption;

use base qw(Koha::Object);

=head1 NAME

SWORD::Publisher::Target - SWORD target object class

=head1 API

=head2 Class methods

=head3 client

    my $client = $target->client;

Method that retrieves the I<SWORD::Publisher::Client> instance for the
instantiated SWORD target.

=cut

sub client {
    my ($self) = @_;

    require SWORD::Publisher::Client;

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

=head2 Internal methods

=head3 to_api_mapping

=cut

sub to_api_mapping {
    return {
        password => undef,
    };
}

=head3 _type

=cut

sub _type {
    return 'KohaPluginComThekeSwordpublisherTarget';
}

1;
