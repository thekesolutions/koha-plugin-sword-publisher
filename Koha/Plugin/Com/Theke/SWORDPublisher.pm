package Koha::Plugin::Com::Theke::SWORDPublisher;

# Copyright 2026 Theke Solutions
#
# This file is part of koha-plugin-sword-publisher.
#
# koha-plugin-sword-publisher is free software; you can redistribute it and/or modify it
# under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 3 of the License, or
# (at your option) any later version.
#
# koha-plugin-sword-publisher is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with koha-plugin-sword-publisher; if not, see <http://www.gnu.org/licenses>.

use Modern::Perl;

use utf8;

use base qw(Koha::Plugins::Base);

use Encode     qw(decode_utf8);
use Mojo::JSON qw(decode_json encode_json);

use Koha::Encryption;

BEGIN {
    my $path = Module::Metadata->find_module_by_name(__PACKAGE__);
    $path =~ s!\.pm$!/lib!;
    unshift @INC, $path;
}

our $VERSION = "0.0.0";

our $metadata = {
    name            => 'SWORD Publisher',
    author          => 'Theke Solutions',
    description     => 'Publish bibliographic records to institutional repositories via SWORDv2',
    date_authored   => '2026-03-18',
    date_updated    => "2026-03-18",
    minimum_version => '22.1100000',
    maximum_version => undef,
    version         => $VERSION,
};

sub new {
    my ( $class, $args ) = @_;

    $args->{'metadata'} = $metadata;

    my $self = $class->SUPER::new($args);

    return $self;
}

=head3 configure

Plugin configuration method — manages SWORD targets

=cut

sub configure {
    my ( $self, $args ) = @_;
    my $cgi = $self->{'cgi'};

    my $template = $self->get_template( { file => 'configure.tt' } );

    if ( scalar $cgi->param('op') && $cgi->param('op') eq 'cud-save' ) {
        my $targets  = decode_json( scalar $cgi->param('targets_json') // '[]' );
        my $existing = decode_json( $self->retrieve_data('targets_json') // '[]' );
        my %old_pw   = map { $_->{id} => $_->{password} } @{$existing};
        my $crypt    = Koha::Encryption->new;

        for my $target ( @{$targets} ) {
            if ( !$target->{password} || $target->{password} eq '********' ) {
                # Unchanged — keep existing encrypted value
                $target->{password} = $old_pw{ $target->{id} } // '';
            } else {
                # New or changed — encrypt
                $target->{password} = '[ENCRYPTED]' . $crypt->encrypt_hex( $target->{password} );
            }
        }

        $self->store_data( { targets_json => encode_json($targets) } );
    }

    $template->param(
        targets_json => $self->_targets_for_display,
    );

    $self->output_html( $template->output() );
}

=head3 install

=cut

sub install {
    my ($self) = @_;

    $self->store_data( { targets_json => '[]' } );

    return 1;
}

=head3 uninstall

=cut

sub uninstall {
    my ($self) = @_;
    return 1;
}

=head3 api_routes

=cut

sub api_routes {
    my ( $self, $args ) = @_;

    return decode_json( $self->mbf_read('openapi.json') );
}

=head3 api_namespace

=cut

sub api_namespace {
    my ($self) = @_;

    return 'sword';
}

=head3 intranet_js

Injects the Publish button and modal on the biblio detail page

=cut

sub intranet_js {
    my ($self) = @_;

    my $intranet_js = decode_utf8( $self->mbf_read('intranet.js') );
    return qq{<script>$intranet_js</script>};
}

=head3 intranet_head

Injects CSS for the modal

=cut

sub intranet_head {
    my ($self) = @_;

    my $css = decode_utf8( $self->mbf_read('intranet.css') );
    return qq{<style>$css</style>};
}

=head3 get_targets

Helper to retrieve parsed targets with decrypted credentials

=cut

sub get_targets {
    my ($self) = @_;

    my $json    = $self->retrieve_data('targets_json') // '[]';
    my $targets = decode_json($json);
    my $crypt   = Koha::Encryption->new;

    for my $target ( @{$targets} ) {
        if ( $target->{password} && $target->{password} =~ s/^\[ENCRYPTED\]// ) {
            $target->{password} = $crypt->decrypt_hex( $target->{password} );
        }
    }

    return $targets;
}

=head3 _targets_for_display

Returns targets JSON with passwords masked for the configuration form

=cut

sub _targets_for_display {
    my ($self) = @_;

    my $json    = $self->retrieve_data('targets_json') // '[]';
    my $targets = decode_json($json);

    for my $target ( @{$targets} ) {
        $target->{password} = '********' if $target->{password};
    }

    return encode_json($targets);
}

1;
