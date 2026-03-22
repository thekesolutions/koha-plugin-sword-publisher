use utf8;

package Koha::Schema::Result::KohaPluginComThekeSwordpublisherTarget;

use strict;
use warnings;

use base 'DBIx::Class::Core';

__PACKAGE__->table("koha_plugin_com_theke_swordpublisher_targets");

__PACKAGE__->add_columns(
    "target_id",
    { data_type => "integer", is_auto_increment => 1, is_nullable => 0 },
    "name",
    { data_type => "varchar", is_nullable => 0, size => 191 },
    "type",
    { data_type => "varchar", is_nullable => 0, size => 50 },
    "service_document_url",
    { data_type => "text", is_nullable => 0 },
    "username",
    { data_type => "varchar", is_nullable => 0, size => 191 },
    "password",
    { data_type => "text", is_nullable => 0 },
    "default_packaging",
    {
        data_type     => "enum",
        default_value => "http://purl.org/net/sword/package/SimpleZip",
        extra         => {
            list => [
                "http://purl.org/net/sword/package/SimpleZip",
                "http://purl.org/net/sword/package/METSDSpaceSIP",
                "http://purl.org/net/sword/package/Binary",
            ],
        },
        is_nullable => 0,
    },
    "attribute_mapping",
    { data_type => "text", is_nullable => 1 },
    "default_url_description",
    { data_type => "varchar", is_nullable => 1, size => 191 },
);

__PACKAGE__->set_primary_key("target_id");

1;
