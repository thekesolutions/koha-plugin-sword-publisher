use utf8;

package Koha::Schema::Result::KohaPluginComThekeSwordpublisherDeposit;

use strict;
use warnings;

use base 'DBIx::Class::Core';

__PACKAGE__->table("koha_plugin_com_theke_swordpublisher_deposits");

__PACKAGE__->add_columns(
    "id",
    { data_type => "integer", is_auto_increment => 1, is_nullable => 0 },
    "biblio_id",
    { data_type => "integer", is_nullable => 0 },
    "target_id",
    { data_type => "integer", is_nullable => 0 },
    "collection_iri",
    { data_type => "text", is_nullable => 0 },
    "location",
    { data_type => "text", is_nullable => 1 },
    "alternate_url",
    { data_type => "text", is_nullable => 1 },
    "status",
    { data_type => "varchar", is_nullable => 0, size => 50 },
    "treatment",
    { data_type => "text", is_nullable => 1 },
    "timestamp",
    {
        data_type                 => "timestamp",
        datetime_undef_if_invalid => 1,
        default_value             => \"current_timestamp",
        is_nullable               => 0,
    },
);

__PACKAGE__->set_primary_key("id");

1;
