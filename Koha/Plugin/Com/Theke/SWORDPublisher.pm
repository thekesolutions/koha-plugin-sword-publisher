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
use Module::Metadata;
use Mojo::JSON qw(decode_json encode_json);

use C4::Context;
use Koha::Database;
use Koha::Encryption;
use Koha::Schema;

BEGIN {
    my $path = Module::Metadata->find_module_by_name(__PACKAGE__);
    $path =~ s!\.pm$!/lib!;
    unshift @INC, $path;

    require Koha::Schema::Result::KohaPluginComThekeSwordpublisherTarget;
    require Koha::Schema::Result::KohaPluginComThekeSwordpublisherDeposit;

    Koha::Schema->register_class(
        KohaPluginComThekeSwordpublisherTarget =>
            'Koha::Schema::Result::KohaPluginComThekeSwordpublisherTarget'
    );
    Koha::Schema->register_class(
        KohaPluginComThekeSwordpublisherDeposit =>
            'Koha::Schema::Result::KohaPluginComThekeSwordpublisherDeposit'
    );

    Koha::Database->schema( { new => 1 } );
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
        my $targets = decode_json( scalar $cgi->param('targets_json') // '[]' );
        my $crypt   = Koha::Encryption->new;
        my $schema  = Koha::Database->new->schema;
        my $rs      = $schema->resultset('KohaPluginComThekeSwordpublisherTarget');

        # Build lookup of existing passwords by id
        my %old_pw;
        my $existing = $rs->search;
        while ( my $row = $existing->next ) {
            $old_pw{ $row->id } = $row->password;
        }

        # Replace all rows
        $rs->delete;

        for my $target ( @{$targets} ) {
            my $pw = $target->{password} // '';
            if ( !$pw || $pw eq '********' ) {
                $pw = $old_pw{ $target->{id} } // '';
            } else {
                $pw = '[ENCRYPTED]' . $crypt->encrypt_hex($pw);
            }

            $rs->create({
                ( $target->{id} && $target->{id} =~ /^\d+$/ ? ( id => $target->{id} ) : () ),
                name                 => $target->{name}                 // '',
                type                 => $target->{type}                 // 'other',
                service_document_url => $target->{service_document_url} // '',
                username             => $target->{username}             // '',
                password             => $pw,
                default_packaging    => $target->{default_packaging},
                attribute_mapping    => encode_json( $target->{attribute_mapping} // {} ),
            });
        }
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

    my $dbh   = C4::Context->dbh;
    my $table = $self->get_qualified_table_name('targets');

    unless ( _table_exists($table) ) {
        $dbh->do(qq{
            CREATE TABLE $table (
                `id`                   INT(11) NOT NULL AUTO_INCREMENT,
                `name`                 VARCHAR(191) NOT NULL,
                `type`                 VARCHAR(50) NOT NULL DEFAULT 'other',
                `service_document_url` TEXT NOT NULL,
                `username`             VARCHAR(191) NOT NULL,
                `password`             TEXT NOT NULL,
                `default_packaging`    TEXT DEFAULT NULL,
                `attribute_mapping`    TEXT DEFAULT NULL,
                PRIMARY KEY (`id`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        });
    }

    my $deposits = $self->get_qualified_table_name('deposits');

    unless ( _table_exists($deposits) ) {
        $dbh->do(qq{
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
        });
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

=head3 get_targets

Helper to retrieve parsed targets with decrypted credentials

=cut

sub get_targets {
    my ($self) = @_;

    my $schema = Koha::Database->new->schema;
    my $rs     = $schema->resultset('KohaPluginComThekeSwordpublisherTarget');
    my $crypt  = Koha::Encryption->new;

    my @targets;
    while ( my $row = $rs->search->next ) {
        my $pw = $row->password // '';
        if ( $pw =~ s/^\[ENCRYPTED\]// ) {
            $pw = $crypt->decrypt_hex($pw);
        }

        push @targets, {
            id                   => $row->id,
            name                 => $row->name,
            type                 => $row->type,
            service_document_url => $row->service_document_url,
            username             => $row->username,
            password             => $pw,
            default_packaging    => $row->default_packaging,
            attribute_mapping    => decode_json( $row->attribute_mapping // '{}' ),
        };
    }

    return \@targets;
}

=head3 _targets_for_display

Returns targets JSON with passwords masked for the configuration form

=cut

sub _targets_for_display {
    my ($self) = @_;

    my $schema = Koha::Database->new->schema;
    my $rs     = $schema->resultset('KohaPluginComThekeSwordpublisherTarget');

    my @targets;
    while ( my $row = $rs->search->next ) {
        push @targets, {
            id                   => $row->id,
            name                 => $row->name,
            type                 => $row->type,
            service_document_url => $row->service_document_url,
            username             => $row->username,
            password             => $row->password ? '********' : '',
            default_packaging    => $row->default_packaging,
            attribute_mapping    => decode_json( $row->attribute_mapping // '{}' ),
        };
    }

    return encode_json(\@targets);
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
