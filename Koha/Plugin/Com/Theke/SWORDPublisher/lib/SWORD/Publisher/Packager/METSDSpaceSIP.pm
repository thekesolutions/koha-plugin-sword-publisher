package SWORD::Publisher::Packager::METSDSpaceSIP;

# Copyright 2026 Theke Solutions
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

use parent 'SWORD::Publisher::Packager';

use XML::LibXML;
use XML::Writer;

=head1 NAME

SWORD::Publisher::Packager::METSDSpaceSIP - DSpace METS SIP packaging

=head2 build_zip

Zips the uploaded files and includes a mets.xml manifest with
Dublin Core metadata extracted from the Atom entry.

=cut

sub build_zip {
    my ( $self, $files, $atom_entry ) = @_;

    my $zip = Archive::Zip->new;
    for my $upload ( @{$files} ) {
        $zip->addString( $upload->slurp, $upload->filename );
    }

    $zip->addString( $self->_build_mets( $files, $atom_entry ), 'mets.xml' );

    return $self->_write_zip($zip);
}

sub _build_mets {
    my ( $self, $files, $atom_entry ) = @_;

    my $xml = XML::Writer->new(
        OUTPUT      => 'self',
        DATA_MODE   => 1,
        DATA_INDENT => 2,
    );

    $xml->xmlDecl('UTF-8');
    $xml->startTag(
        'mets',
        'xmlns'              => 'http://www.loc.gov/METS/',
        'xmlns:xlink'        => 'http://www.w3.org/1999/xlink',
        'xmlns:xsi'          => 'http://www.w3.org/2001/XMLSchema-instance',
        'xmlns:dim'          => 'http://www.dspace.org/xmlns/dspace/dim',
        'xsi:schemaLocation' => 'http://www.loc.gov/METS/ http://www.loc.gov/standards/mets/mets.xsd',
    );

    # dmdSec with DIM metadata from atom entry
    $xml->startTag( 'dmdSec', ID => 'dmd_1' );
    $xml->startTag( 'mdWrap', MDTYPE => 'OTHER', OTHERMDTYPE => 'DIM' );
    $xml->startTag('xmlData');
    $xml->startTag( 'dim:field', mdschema => 'dim', element => 'dim' );
    $self->_emit_dim_fields( $xml, $atom_entry );
    $xml->endTag('dim:field');
    $xml->endTag('xmlData');
    $xml->endTag('mdWrap');
    $xml->endTag('dmdSec');

    # fileSec
    $xml->startTag('fileSec');
    $xml->startTag( 'fileGrp', ID => 'group_1', USE => 'CONTENT' );
    my $i = 0;
    for my $upload ( @{$files} ) {
        $i++;
        $xml->startTag(
            'file', ID => "file_$i",
            MIMETYPE => $upload->headers->content_type // 'application/octet-stream'
        );
        $xml->emptyTag( 'FLocat', 'LOCTYPE' => 'URL', 'xlink:href' => $upload->filename );
        $xml->endTag('file');
    }
    $xml->endTag('fileGrp');
    $xml->endTag('fileSec');

    # structMap
    $xml->startTag( 'structMap', ID => 'struct_1', TYPE => 'LOGICAL' );
    $xml->startTag( 'div', ID => 'div_1', DMDID => 'dmd_1', TYPE => 'DSpace Item' );
    $i = 0;
    for my $upload ( @{$files} ) {
        $i++;
        $xml->startTag( 'div', ID => "div_file_$i", TYPE => 'DSpace Bitstream' );
        $xml->emptyTag( 'fptr', FILEID => "file_$i" );
        $xml->endTag('div');
    }
    $xml->endTag('div');
    $xml->endTag('structMap');

    $xml->endTag('mets');

    return $xml->end();
}

sub _emit_dim_fields {
    my ( $self, $xml, $atom_entry ) = @_;

    my $doc = XML::LibXML->load_xml( string => $atom_entry );
    my $xpc = XML::LibXML::XPathContext->new($doc);
    $xpc->registerNs( 'atom',    'http://www.w3.org/2005/Atom' );
    $xpc->registerNs( 'dcterms', 'http://purl.org/dc/terms/' );

    # Map dcterms elements to DSpace DIM schema/element pairs
    my %dim_map = (
        'dcterms:title'       => { schema => 'dc', element => 'title' },
        'dcterms:creator'     => { schema => 'dc', element => 'contributor', qualifier => 'author' },
        'dcterms:contributor' => { schema => 'dc', element => 'contributor', qualifier => 'other' },
        'dcterms:description' => { schema => 'dc', element => 'description', qualifier => 'abstract' },
        'dcterms:publisher'   => { schema => 'dc', element => 'publisher' },
        'dcterms:date'        => { schema => 'dc', element => 'date', qualifier => 'issued' },
        'dcterms:identifier'  => { schema => 'dc', element => 'identifier' },
        'dcterms:subject'     => { schema => 'dc', element => 'subject' },
        'dcterms:language'    => { schema => 'dc', element => 'language', qualifier => 'iso' },
        'dcterms:format'      => { schema => 'dc', element => 'format' },
        'dcterms:relation'    => { schema => 'dc', element => 'relation' },
    );

    for my $dc_name ( sort keys %dim_map ) {
        my @nodes = $xpc->findnodes( "//$dc_name", $doc );
        for my $node (@nodes) {
            my $value = $node->textContent;
            next unless defined $value && $value =~ /\S/;

            my $dim  = $dim_map{$dc_name};
            my %attr = ( mdschema => $dim->{schema}, element => $dim->{element} );
            $attr{qualifier} = $dim->{qualifier} if $dim->{qualifier};

            $xml->dataElement( 'dim:field', $value, %attr );
        }
    }
}

1;
