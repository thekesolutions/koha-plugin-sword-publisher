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
# along with koha-plugin-sword-publisher; if not, see <https://www.gnu.org/licenses>.

use Modern::Perl;

use utf8;

use base qw(Koha::Plugins::Base);

use Encode qw(decode_utf8);
use Module::Metadata;
use Mojo::JSON qw(decode_json encode_json);

use C4::Context;
use Koha::Database;
use Koha::Encryption;
use Koha::Plugins;
use Koha::Schema;

BEGIN {
    my $path = Module::Metadata->find_module_by_name(__PACKAGE__);
    $path =~ s!\.pm$!/lib!;
    unshift @INC, $path
        unless grep { $_ eq $path } @INC;

    require Koha::Schema::Result::KohaPluginComThekeSwordpublisherTarget;
    require Koha::Schema::Result::KohaPluginComThekeSwordpublisherDeposit;

    Koha::Schema->register_class(
        KohaPluginComThekeSwordpublisherTarget => 'Koha::Schema::Result::KohaPluginComThekeSwordpublisherTarget' );
    Koha::Schema->register_class(
        KohaPluginComThekeSwordpublisherDeposit => 'Koha::Schema::Result::KohaPluginComThekeSwordpublisherDeposit' );

    Koha::Database->schema( { new => 1 } );
}

our $VERSION = "1.0.11";

our $metadata = {
    name            => 'SWORD Publisher',
    author          => 'Theke Solutions',
    description     => 'Publish bibliographic records to institutional repositories via SWORDv2',
    date_authored   => '2026-03-18',
    date_updated    => "1970-01-01",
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

    my $template = $self->get_template( { file => 'configure.tt' } );

    my @converter_plugins = map {
        { class => ref($_), name => $_->get_metadata->{name} }
    } Koha::Plugins->new->GetPlugins({ method => 'generate_sword_metadata' });

    $template->param(
        targets_json      => $self->_targets_for_display,
        converter_plugins => encode_json( \@converter_plugins ),
    );

    $self->output_html( $template->output() );
}

=head3 install

=cut

sub install {
    my ($self) = @_;

    my $dbh   = C4::Context->dbh;
    my $table = $self->get_qualified_table_name('targets');

    unless ( _table_exists($table) ) {
        $dbh->do(
            qq{
            CREATE TABLE $table (
                `target_id`            INT(11) NOT NULL AUTO_INCREMENT,
                `name`                 VARCHAR(191) NOT NULL,
                `type`                 VARCHAR(50) NOT NULL DEFAULT 'other',
                `service_document_url` TEXT NOT NULL,
                `username`             VARCHAR(191) NOT NULL,
                `password`             TEXT NOT NULL,
                `attribute_mapping`    TEXT DEFAULT NULL,
                `metadata_plugin_class` VARCHAR(191) DEFAULT NULL,
                `default_url_description` VARCHAR(191) DEFAULT NULL,
                PRIMARY KEY (`target_id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        }
        );
    }

    my $deposits = $self->get_qualified_table_name('deposits');

    unless ( _table_exists($deposits) ) {
        $dbh->do(
            qq{
            CREATE TABLE $deposits (
                `id`             INT(11) NOT NULL AUTO_INCREMENT,
                `biblio_id`      INT(11) NOT NULL,
                `target_id`      INT(11) NOT NULL,
                `collection_iri` TEXT NOT NULL,
                `location`       TEXT DEFAULT NULL,
                `alternate_url`  TEXT DEFAULT NULL,
                `status`         VARCHAR(50) NOT NULL,
                `treatment`      TEXT DEFAULT NULL,
                `timestamp`      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `biblio_id` (`biblio_id`),
                KEY `target_id` (`target_id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        }
        );
    }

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

=head2 Factory methods

Lazy-load lib classes to avoid double-loading warnings.

=cut

sub sword_targets {
    require SWORD::Publisher::Targets;
    return SWORD::Publisher::Targets->new;
}

sub sword_target {
    my ( $self, $data ) = @_;
    require SWORD::Publisher::Target;
    return SWORD::Publisher::Target->new($data);
}

sub sword_find_target {
    my ( $self, $id ) = @_;
    require SWORD::Publisher::Targets;
    return SWORD::Publisher::Targets->find($id);
}

sub sword_deposit {
    my ( $self, $data ) = @_;
    require SWORD::Publisher::Deposit;
    return SWORD::Publisher::Deposit->new($data);
}

sub sword_deposits {
    require SWORD::Publisher::Deposits;
    return SWORD::Publisher::Deposits->new;
}

sub sword_client {
    my ( $self, %args ) = @_;
    require SWORD::Publisher::Client;
    return SWORD::Publisher::Client->new(%args);
}

sub sword_metadata_converter {
    require SWORD::Publisher::MetadataConverter;
    return SWORD::Publisher::MetadataConverter->new;
}

=head3 get_targets

Helper to retrieve parsed targets with decrypted credentials

=cut

sub get_targets {
    my ($self) = @_;

    my $crypt = Koha::Encryption->new;
    my @targets;

    my $set = $self->sword_targets;
    while ( my $t = $set->next ) {
        my $pw = $t->password // '';
        if ( $pw =~ s/^\[ENCRYPTED\]// ) {
            $pw = $crypt->decrypt_hex($pw);
        }

        push @targets, {
            target_id               => $t->target_id,
            name                    => $t->name,
            type                    => $t->type,
            service_document_url    => $t->service_document_url,
            username                => $t->username,
            password                => $pw,
            attribute_mapping       => decode_json( $t->attribute_mapping // '{}' ),
            metadata_plugin_class   => $t->metadata_plugin_class,
            default_url_description => $t->default_url_description,
        };
    }

    return \@targets;
}

=head3 _targets_for_display

Returns targets JSON with passwords masked for the configuration form

=cut

sub _targets_for_display {
    my ($self) = @_;

    my @targets;

    return encode_json( \@targets )
        unless _table_exists( $self->get_qualified_table_name('targets') );

    my $set = $self->sword_targets;
    while ( my $t = $set->next ) {
        push @targets, {
            target_id               => $t->target_id,
            name                    => $t->name,
            type                    => $t->type,
            service_document_url    => $t->service_document_url,
            username                => $t->username,
            password                => $t->password ? '********' : '',
            attribute_mapping       => decode_json( $t->attribute_mapping // '{}' ),
            metadata_plugin_class   => $t->metadata_plugin_class,
            default_url_description => $t->default_url_description,
        };
    }

    return encode_json( \@targets );
}

=head3 _table_exists (helper)

=cut

sub _table_exists {
    my ($table) = @_;
    eval {
        C4::Context->dbh->{PrintError} = 0;
        C4::Context->dbh->{RaiseError} = 1;
        C4::Context->dbh->do(qq{SELECT * FROM $table WHERE 1 = 0 });
    };
    return 1 unless $@;
    return 0;
}

1;
