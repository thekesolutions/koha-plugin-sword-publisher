package Koha::Plugin::Com::Theke::SWORDPublisher::Controller;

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
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

use Modern::Perl;

use Mojo::Base 'Mojolicious::Controller';

use Try::Tiny;

use Mojo::JSON qw(decode_json encode_json);

use Koha::Biblios;
use Koha::Database;

use Koha::Plugin::Com::Theke::SWORDPublisher;

use SWORD::Publisher::Client;
use SWORD::Publisher::MetadataConverter;

=head1 Koha::Plugin::Com::Theke::SWORDPublisher::Controller

Controller for SWORD Publisher plugin API endpoints

=head2 Class methods

=head3 list_targets

Returns the list of configured SWORD targets (without credentials)

=cut

sub list_targets {
    my $c = shift->openapi->valid_input or return;

    return try {
        my $plugin  = Koha::Plugin::Com::Theke::SWORDPublisher->new;
        my $targets = $plugin->get_targets;

        # Strip credentials for the listing
        my @safe = map {
            {
                id   => $_->{id},
                name => $_->{name},
                type => $_->{type},
            }
        } @{$targets};

        return $c->render( status => 200, openapi => \@safe );
    } catch {
        return $c->render( status => 500, openapi => { error => "Unhandled exception: $_" } );
    };
}

=head3 add_target

Creates a new SWORD target

=cut

sub add_target {
    my $c = shift->openapi->valid_input or return;

    my $body = $c->req->json;

    return try {
        my $crypt = Koha::Encryption->new;
        my $rs    = Koha::Database->new->schema->resultset('KohaPluginComThekeSwordpublisherTarget');

        my $row = $rs->create({
            name                 => $body->{name}                 // '',
            type                 => $body->{type}                 // 'other',
            service_document_url => $body->{service_document_url} // '',
            username             => $body->{username}             // '',
            password             => $body->{password} ? '[ENCRYPTED]' . $crypt->encrypt_hex( $body->{password} ) : '',
            default_packaging    => $body->{default_packaging},
            attribute_mapping    => encode_json( $body->{attribute_mapping} // {} ),
        });

        return $c->render( status => 201, openapi => { id => $row->id } );
    } catch {
        return $c->render( status => 500, openapi => { error => "Failed to create target: $_" } );
    };
}

=head3 update_target

Updates an existing SWORD target

=cut

sub update_target {
    my $c = shift->openapi->valid_input or return;

    my $target_id = $c->param('target_id');
    my $body      = $c->req->json;

    return try {
        my $rs  = Koha::Database->new->schema->resultset('KohaPluginComThekeSwordpublisherTarget');
        my $row = $rs->find($target_id);

        unless ($row) {
            return $c->render( status => 404, openapi => { error => "Target not found" } );
        }

        my %update = (
            name                 => $body->{name}                 // $row->name,
            type                 => $body->{type}                 // $row->type,
            service_document_url => $body->{service_document_url} // $row->service_document_url,
            username             => $body->{username}             // $row->username,
            default_packaging    => $body->{default_packaging}    // $row->default_packaging,
            attribute_mapping    => encode_json( $body->{attribute_mapping} // decode_json( $row->attribute_mapping // '{}' ) ),
        );

        # Only re-encrypt if password actually changed
        if ( $body->{password} && $body->{password} ne '********' ) {
            my $crypt = Koha::Encryption->new;
            $update{password} = '[ENCRYPTED]' . $crypt->encrypt_hex( $body->{password} );
        }

        $row->update(\%update);

        return $c->render( status => 200, openapi => { id => $row->id } );
    } catch {
        return $c->render( status => 500, openapi => { error => "Failed to update target: $_" } );
    };
}

=head3 delete_target

Deletes a SWORD target

=cut

sub delete_target {
    my $c = shift->openapi->valid_input or return;

    my $target_id = $c->param('target_id');

    return try {
        my $rs  = Koha::Database->new->schema->resultset('KohaPluginComThekeSwordpublisherTarget');
        my $row = $rs->find($target_id);

        unless ($row) {
            return $c->render( status => 404, openapi => { error => "Target not found" } );
        }

        $row->delete;

        return $c->render( status => 204, openapi => q{} );
    } catch {
        return $c->render( status => 500, openapi => { error => "Failed to delete target: $_" } );
    };
}

=head3 get_collections

Fetches the SWORD service document for a target and returns the collection tree

=cut

sub get_collections {
    my $c = shift->openapi->valid_input or return;

    my $target_id = $c->param('target_id');

    return try {
        my $plugin  = Koha::Plugin::Com::Theke::SWORDPublisher->new;
        my $targets = $plugin->get_targets;

        my ($target) = grep { $_->{id} == $target_id } @{$targets};

        unless ($target) {
            return $c->render( status => 404, openapi => { error => "Target not found" } );
        }

        my $client = SWORD::Publisher::Client->new(
            username => $target->{username},
            password => $target->{password},
        );

        my $collections = $client->get_service_document( $target->{service_document_url} );

        return $c->render( status => 200, openapi => $collections );
    } catch {
        return $c->render( status => 500, openapi => { error => "Failed to fetch collections: $_" } );
    };
}

=head3 test_connection

Tests connectivity to a SWORD target by fetching its service document

=cut

sub test_connection {
    my $c = shift->openapi->valid_input or return;

    my $body = $c->req->json;

    return try {
        my $client = SWORD::Publisher::Client->new(
            username => $body->{username},
            password => $body->{password},
        );

        my $workspaces = $client->get_service_document( $body->{service_document_url} );
        my $count = 0;
        $count += scalar @{ $_->{collections} // [] } for @{$workspaces};

        return $c->render(
            status  => 200,
            openapi => {
                success           => Mojo::JSON->true,
                collections_count => $count,
            }
        );
    } catch {
        return $c->render(
            status  => 200,
            openapi => { success => Mojo::JSON->false, error => "$_" }
        );
    };
}

=head3 publish

Deposits a biblio's metadata and uploaded files to a SWORD collection

=cut

sub publish {
    my $c = shift->openapi->valid_input or return;

    my $biblio_id      = $c->param('biblio_id');
    my $target_id      = $c->param('target_id');
    my $collection_iri = $c->param('collection_iri');

    my $biblio = Koha::Biblios->find( $biblio_id, { prefetch => 'metadata' } );

    unless ($biblio) {
        return $c->render( status => 404, openapi => { error => "Biblio not found" } );
    }

    return try {
        my $plugin  = Koha::Plugin::Com::Theke::SWORDPublisher->new;
        my $targets = $plugin->get_targets;

        my ($target) = grep { $_->{id} == $target_id } @{$targets};

        unless ($target) {
            return $c->render( status => 404, openapi => { error => "Target not found" } );
        }

        # Convert MARC to Atom Entry with DC terms
        my $record    = $biblio->metadata->record;
        my $converter = SWORD::Publisher::MetadataConverter->new;
        my $atom_entry =
            $converter->marc_to_atom_entry( $record, $target->{attribute_mapping} // {} );

        # Collect uploaded files
        my @uploads = $c->req->every_upload('file');

        my $client = SWORD::Publisher::Client->new(
            username => $target->{username},
            password => $target->{password},
        );

        my $receipt = $client->deposit(
            collection_iri => $collection_iri,
            atom_entry     => $atom_entry,
            files          => \@uploads,
            packaging      => $target->{default_packaging}
                // 'http://purl.org/net/sword/package/SimpleZip',
        );

        # Record deposit history
        Koha::Database->new->schema->resultset('KohaPluginComThekeSwordpublisherDeposit')->create({
            biblio_id      => $biblio_id,
            target_id      => $target_id,
            collection_iri => $collection_iri,
            location       => $receipt->{location},
            alternate_url  => $receipt->{alternate_url},
            status         => $receipt->{status},
            treatment      => $receipt->{treatment},
        });

        return $c->render( status => 201, openapi => $receipt );
    } catch {
        return $c->render( status => 500, openapi => { error => "Deposit failed: $_" } );
    };
}

=head3 list_deposits

Returns deposit history, optionally filtered by biblio_id

=cut

sub list_deposits {
    my $c = shift->openapi->valid_input or return;

    return try {
        my $rs = Koha::Database->new->schema->resultset('KohaPluginComThekeSwordpublisherDeposit');

        my %filter;
        $filter{biblio_id} = $c->param('biblio_id') if $c->param('biblio_id');

        my @deposits;
        my $results = $rs->search( \%filter, { order_by => { -desc => 'timestamp' } } );
        while ( my $row = $results->next ) {
            push @deposits, {
                id             => $row->id,
                biblio_id      => $row->biblio_id,
                target_id      => $row->target_id,
                collection_iri => $row->collection_iri,
                location       => $row->location,
                alternate_url  => $row->alternate_url,
                status         => $row->status,
                treatment      => $row->treatment,
                timestamp      => $row->timestamp . '',
            };
        }

        return $c->render( status => 200, openapi => \@deposits );
    } catch {
        return $c->render( status => 500, openapi => { error => "Unhandled exception: $_" } );
    };
}

1;
