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
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

use Modern::Perl;

use Mojo::Base 'Mojolicious::Controller';

use Try::Tiny;
use Scalar::Util qw( blessed );

use Mojo::JSON qw(decode_json encode_json);

use C4::Biblio qw( ModBiblio );
use Koha::Biblios;
use MARC::Field;

use Koha::Plugin::Com::Theke::SWORDPublisher;

use Module::Load qw( load );

my $plugin = Koha::Plugin::Com::Theke::SWORDPublisher->new;

=head1 Koha::Plugin::Com::Theke::SWORDPublisher::Controller

Controller for SWORD Publisher plugin API endpoints

=head2 Class methods

=head3 list_targets

Returns the list of configured SWORD targets (without credentials)

=cut

sub list_targets {
    my $c = shift->openapi->valid_input or return;

    return try {
        return $c->render( status => 200, openapi => $c->objects->search( $plugin->sword_targets ) );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 list_targets_for_dropdown

Returns a minimal list of targets for the publish dropdown

=cut

sub list_targets_for_dropdown {
    my $c = shift->openapi->valid_input or return;

    return try {
        my @targets;
        my $set = $plugin->sword_targets;
        while ( my $t = $set->next ) {
            push @targets, {
                target_id => $t->target_id,
                name      => $t->name,
                type      => $t->type,
            };
        }
        return $c->render( status => 200, openapi => \@targets );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 add_target

Creates a new SWORD target

=cut

sub add_target {
    my $c = shift->openapi->valid_input or return;

    my $body = $c->req->json;

    my $has_mapping = $body->{attribute_mapping} && keys %{ $body->{attribute_mapping} };
    my $has_plugin  = $body->{metadata_plugin_class};

    if ( $has_mapping && $has_plugin ) {
        return $c->render( status => 400, openapi => { error => "Set either attribute_mapping or metadata_plugin_class, not both" } );
    }

    # Clear the unused field
    $body->{metadata_plugin_class} = undef unless $has_plugin;
    $body->{attribute_mapping}     = {}    if $has_plugin;

    return try {
        my $crypt = Koha::Encryption->new;

        # Verify encryption round-trip before storing
        if ( $body->{password} ) {
            my $test_enc = $crypt->encrypt_hex( $body->{password} );
            my $test_dec = $crypt->decrypt_hex($test_enc);
            unless ( $test_dec eq $body->{password} ) {
                return $c->render(
                    status  => 500,
                    openapi => { error => "Encryption key misconfigured: password round-trip failed. Check encryption_key in koha-conf.xml." }
                );
            }
        }

        $body->{password} =
            $body->{password}
            ? '[ENCRYPTED]' . $crypt->encrypt_hex( $body->{password} )
            : '';
        $body->{attribute_mapping} = encode_json( $body->{attribute_mapping} // {} );

        my $target = $plugin->sword_target($body)->store;

        $c->res->headers->location( $c->req->url->to_string . '/' . $target->target_id );
        return $c->render(
            status  => 201,
            openapi => $c->objects->to_api($target),
        );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 update_target

Updates an existing SWORD target

=cut

sub update_target {
    my $c = shift->openapi->valid_input or return;

    my $target = $plugin->sword_find_target( $c->param('target_id') );

    return $c->render_resource_not_found("Target")
        unless $target;

    return try {
        my $body = $c->req->json;

        my $has_mapping = $body->{attribute_mapping} && keys %{ $body->{attribute_mapping} };
        my $has_plugin  = $body->{metadata_plugin_class};

        if ( $has_mapping && $has_plugin ) {
            return $c->render( status => 400, openapi => { error => "Set either attribute_mapping or metadata_plugin_class, not both" } );
        }

        $body->{metadata_plugin_class} = undef unless $has_plugin;
        $body->{attribute_mapping}     = {}    if $has_plugin;

        # Only re-encrypt if password actually changed
        if ( $body->{password} && $body->{password} ne '********' ) {
            my $crypt = Koha::Encryption->new;

            my $test_enc = $crypt->encrypt_hex( $body->{password} );
            my $test_dec = $crypt->decrypt_hex($test_enc);
            unless ( $test_dec eq $body->{password} ) {
                return $c->render(
                    status  => 500,
                    openapi => { error => "Encryption key misconfigured: password round-trip failed. Check encryption_key in koha-conf.xml." }
                );
            }

            $body->{password} = '[ENCRYPTED]' . $crypt->encrypt_hex( $body->{password} );
        } else {
            delete $body->{password};
        }

        $body->{attribute_mapping} = encode_json( $body->{attribute_mapping} // {} );

        $target->set($body)->store;

        return $c->render( status => 200, openapi => $c->objects->to_api($target) );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 delete_target

Deletes a SWORD target

=cut

sub delete_target {
    my $c = shift->openapi->valid_input or return;

    my $target = $plugin->sword_find_target( $c->param('target_id') );

    return $c->render_resource_not_found("Target")
        unless $target;

    return try {
        $target->delete;
        return $c->render_resource_deleted;
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 get_collections

Fetches the SWORD service document for a target and returns the collection tree

=cut

sub get_collections {
    my $c = shift->openapi->valid_input or return;

    my $target = $plugin->sword_find_target( $c->param('target_id') );

    return $c->render_resource_not_found("Target")
        unless $target;

    return try {
        my $collections = $target->client->get_service_document( $target->service_document_url );
        return $c->render( status => 200, openapi => $collections );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 get_sub_collections

Fetches a nested SWORD service document for sub-collection browsing

=cut

sub get_sub_collections {
    my $c = shift->openapi->valid_input or return;

    my $target = $plugin->sword_find_target( $c->param('target_id') );

    return $c->render_resource_not_found("Target")
        unless $target;

    my $body = $c->req->json;

    return try {
        my $collections = $target->client->get_service_document( $body->{url} );
        return $c->render( status => 200, openapi => $collections );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 get_community_tree

Fetches the DSpace community/collection hierarchy via the REST API and
maps SWORD collection hrefs onto the tree nodes.

=cut

sub get_community_tree {
    my $c = shift->openapi->valid_input or return;

    my $target = $plugin->sword_find_target( $c->param('target_id') );

    return $c->render_resource_not_found("Target")
        unless $target;

    return try {
        # Derive DSpace base URL from service document URL
        my $sd_url   = $target->service_document_url;
        my $base_url = $sd_url;
        $base_url =~ s{/server/swordv2/servicedocument.*}{};

        # Fetch SWORD service document for collection hrefs
        my $workspaces = $target->client->get_service_document($sd_url);
        my %href_by_name;
        for my $ws ( @{$workspaces} ) {
            for my $col ( @{ $ws->{collections} } ) {
                $href_by_name{ $col->{title} } = $col->{href};
            }
        }

        # Fetch DSpace REST API community tree
        my $tree = $target->client->get_community_tree($base_url);

        # Map SWORD hrefs onto collection nodes
        my $map_hrefs;
        $map_hrefs = sub {
            my ($nodes) = @_;
            for my $node ( @{$nodes} ) {
                if ( $node->{type} eq 'collection' ) {
                    $node->{href} = $href_by_name{ $node->{name} } // '';
                    delete $node->{id};
                }
                $map_hrefs->( $node->{children} ) if $node->{children};
            }
        };
        $map_hrefs->($tree);

        return $c->render( status => 200, openapi => $tree );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 test_connection

Tests connectivity to a SWORD target by fetching its service document

=cut

sub test_connection {
    my $c = shift->openapi->valid_input or return;

    my $body = $c->req->json;

    return try {
        my $client;

        # For saved targets with masked password, use stored credentials
        if ( $body->{password} eq '********' && $body->{target_id} ) {
            my $target = $plugin->sword_find_target( $body->{target_id} );
            $client = $target->client if $target;
        }

        $client //= $plugin->sword_client(
            username => $body->{username},
            password => $body->{password},
        );

        my $workspaces = $client->get_service_document( $body->{service_document_url} );
        my $count      = 0;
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

=head3 metadata_preview

Returns the Atom entry metadata that would be sent during deposit

=cut

sub metadata_preview {
    my $c = shift->openapi->valid_input or return;

    my $biblio = Koha::Biblios->find( $c->param('biblio_id'), { prefetch => 'metadata' } );

    return $c->render_resource_not_found("Bibliographic record")
        unless $biblio;

    my $target = $plugin->sword_find_target( $c->param('target_id') );

    return $c->render_resource_not_found("Target")
        unless $target;

    return try {
        my $record    = $biblio->metadata->record;
        my $converter = $plugin->sword_metadata_converter;
        my $mapping   = decode_json( $target->attribute_mapping // '{}' );

        my $fields;
        if ( my $plugin_class = $target->metadata_plugin_class ) {
            load $plugin_class;
            my $plugin = $plugin_class->new;
            $fields = $plugin->can('preview_sword_metadata')
                ? $plugin->preview_sword_metadata( $record )
                : $converter->marc_to_atom_fields( $record, $mapping );
        } else {
            $fields = $converter->marc_to_atom_fields( $record, $mapping );
        }

        return $c->render(
            status  => 200,
            openapi => $fields,
        );
    } catch {
        $c->unhandled_exception($_);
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

    return $c->render_resource_not_found("Bibliographic record")
        unless $biblio;

    my $target = $plugin->sword_find_target($target_id);

    return $c->render_resource_not_found("Target")
        unless $target;

    return try {

        # Convert MARC to Atom Entry with DC terms
        my $record     = $biblio->metadata->record;
        my $converter  = $plugin->sword_metadata_converter;
        my $mapping    = decode_json( $target->attribute_mapping // '{}' );
        my $atom_entry;

        if ( my $plugin_class = $target->metadata_plugin_class ) {
            load $plugin_class;
            my $plugin = $plugin_class->new;
            $atom_entry = $plugin->generate_sword_metadata( $record );
        } else {
            $atom_entry = $converter->marc_to_atom_entry( $record, $mapping );
        }

        # Collect uploaded files
        my @uploads = map { ref $_ eq 'ARRAY' ? @$_ : $_ } $c->req->every_upload('file');

        my $receipt = $target->client->deposit(
            collection_iri => $collection_iri,
            atom_entry     => $atom_entry,
            files          => \@uploads,
            packaging      => 'http://purl.org/net/sword/package/METSDSpaceSIP',
        );

        # Record deposit history
        $plugin->sword_deposit(
            {
                biblio_id      => $biblio_id,
                target_id      => $target_id,
                collection_iri => $collection_iri,
                location       => $receipt->{location},
                alternate_url  => $receipt->{alternate_url},
                status         => $receipt->{status},
                treatment      => $receipt->{treatment},
            }
        )->store;

        $receipt->{default_url_description} = $target->default_url_description;

        return $c->render( status => 201, openapi => $receipt );
    } catch {
        if ( blessed $_ && $_->isa('SWORD::Publisher::Exception::DepositFailed') ) {
            $c->app->log->error( $_->message );
            return $c->render(
                status  => 502,
                openapi => {
                    error      => $_->message,
                    error_code => 'deposit_failed',
                }
            );
        }
        $c->unhandled_exception($_);
    };
}

=head3 list_deposits

Returns deposit history, optionally filtered by biblio_id

=cut

sub list_deposits {
    my $c = shift->openapi->valid_input or return;

    return try {
        return $c->render( status => 200, openapi => $c->objects->search( $plugin->sword_deposits ) );
    } catch {
        $c->unhandled_exception($_);
    };
}

=head3 add_url

Adds a URL (856 field) to a biblio record

=cut

sub add_url {
    my $c = shift->openapi->valid_input or return;

    my $biblio_id = $c->param('biblio_id');
    my $body      = $c->req->json;

    my $biblio = Koha::Biblios->find($biblio_id);

    return $c->render_resource_not_found("Bibliographic record")
        unless $biblio;

    return try {
        my $record = $biblio->metadata->record;

        my $field = MARC::Field->new(
            '856', '4', '0',
            'u' => $body->{url},
            ( $body->{description} ? ( 'z' => $body->{description} ) : () ),
        );
        $record->append_fields($field);

        C4::Biblio::ModBiblio( $record, $biblio_id, $biblio->frameworkcode );

        return $c->render(
            status  => 201,
            openapi => {
                url         => $body->{url},
                description => $body->{description},
            }
        );
    } catch {
        $c->unhandled_exception($_);
    };
}

1;
