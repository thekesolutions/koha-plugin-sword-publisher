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

use Encode;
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

    $zip->addString( Encode::encode( 'UTF-8', $self->_build_mets( $files, $atom_entry ) ), 'mets.xml' );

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
        'PROFILE'            => 'DSpace METS SIP Profile 1.0',
        'OBJID'              => 'sword-export',
    );

    # dmdSec with DIM metadata from atom entry
    $xml->startTag( 'dmdSec', ID => 'dmd_1' );
    $xml->startTag( 'mdWrap', MDTYPE => 'OTHER', OTHERMDTYPE => 'DIM' );
    $xml->startTag('xmlData');
    $xml->startTag('dim:dim');
    $self->_emit_dim_fields( $xml, $atom_entry );
    $xml->endTag('dim:dim');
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

    # atom:title → dc.title
    my $title = $xpc->findvalue('//atom:title');
    if ( $title && $title =~ /\S/ ) {
        $xml->dataElement( 'dim:field', $title, mdschema => 'dc', element => 'title' );
    }

    # atom:summary → dc.description.abstract
    my $summary = $xpc->findvalue('//atom:summary');
    if ( $summary && $summary =~ /\S/ ) {
        $xml->dataElement( 'dim:field', $summary, mdschema => 'dc', element => 'description', qualifier => 'abstract' );
    }

    # atom:author → dc.contributor.author
    my %seen_values;
    for my $node ( $xpc->findnodes('//atom:author/atom:name') ) {
        my $value = $node->textContent;
        next unless defined $value && $value =~ /\S/;
        $xml->dataElement( 'dim:field', $value, mdschema => 'dc', element => 'contributor', qualifier => 'author' );
        $seen_values{"dc.contributor.author:$value"} = 1;
    }

    # Process dc.* elements from mapping (embedded as <dc:element.qualifier> in atom entry)
    for my $node ( $xpc->findnodes('//dcterms:*') ) {
        my $value = $node->textContent;
        next unless defined $value && $value =~ /\S/;

        my $dim_field = $node->getAttribute('dim') or next;

        # Skip if already emitted from atom elements above
        next if $dim_field eq 'dc.title';
        next if $dim_field eq 'dc.description.abstract';
        next if $seen_values{"$dim_field:$value"};

        my @parts = split /\./, $dim_field;
        next unless @parts >= 2;

        my %attr = ( mdschema => $parts[0], element => $parts[1] );
        $attr{qualifier} = $parts[2] if $parts[2];

        $xml->dataElement( 'dim:field', $value, %attr );
    }
}

1;
